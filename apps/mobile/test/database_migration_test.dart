// Exercises AppDatabase's real onCreate/onUpgrade callbacks (not a
// reimplementation of them) so schema changes across the app's released
// versions are verified to (a) not lose existing data and (b) leave the
// expected columns/defaults in place for a fresh install.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('fresh install (onCreate) has every expected column', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );

    final peerColumns = await _columnNames(db, 'peer');
    expect(
      peerColumns,
      containsAll([
        'id',
        'device_name',
        'role',
        'ip',
        'port',
        'key',
        'public_key',
        'created_at',
      ]),
    );

    final callColumns = await _columnNames(db, 'call_event');
    expect(
      callColumns,
      containsAll([
        'id',
        'direction',
        'number',
        'contact_name',
        'status',
        'timestamp',
      ]),
    );

    final smsColumns = await _columnNames(db, 'sms_message');
    expect(
      smsColumns,
      containsAll([
        'id',
        'thread_id',
        'address',
        'contact_name',
        'body',
        'status',
      ]),
    );

    final knownNetworkColumns = await _columnNames(db, 'known_network');
    expect(
      knownNetworkColumns,
      containsAll(['peer_id', 'subnet_prefix', 'ip', 'port', 'last_seen_at']),
    );

    final notificationColumns = await _columnNames(db, 'notification_event');
    expect(
      notificationColumns,
      containsAll([
        'id',
        'native_id',
        'package_name',
        'app_name',
        'title',
        'text',
        'timestamp',
        'owner_user_id',
        'owner_device_id',
      ]),
    );

    await db.close();
  });

  test(
    'version eleven upgrade preserves owned and ownerless history',
    () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 11,
          singleInstance: false,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      for (final owner in [false, true]) {
        await db.insert('notification_event', {
          'id': owner ? 'owned' : 'legacy',
          'native_id': '',
          'package_name': '',
          'app_name': '',
          'title': '',
          'text': '',
          'encrypted': '',
          'timestamp': 1,
          'created_at': 1,
          'owner_user_id': owner ? 'user' : null,
          'owner_device_id': owner ? 'device' : null,
        });
      }
      await db.update('local_history_policy', {
        'retention_days': 7,
      }, where: 'id = 1');
      await AppDatabase.instance.upgradeTables(db, 11, 12);
      expect(await db.query('notification_event'), hasLength(2));
      expect(
        (await db.query('local_history_policy')).single['retention_days'],
        7,
      );
      expect(await db.query('scoped_history_policy'), isEmpty);
    },
  );

  test('version nine upgrade adds isolated synthetic relay metadata', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 9,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    addTearDown(db.close);
    await db.insert('peer', {
      'id': 'retained',
      'device_name': '',
      'role': 'source',
      'ip': '0',
      'port': 1,
      'key': 'legacy',
      'public_key': '',
      'created_at': 1,
    });
    await AppDatabase.instance.upgradeTables(db, 9, 10);
    expect(
      await _columnNames(db, 'test_relay_status'),
      containsAll([
        'user_id',
        'device_id',
        'peer_device_id',
        'message_id',
        'status',
        'updated_at',
      ]),
    );
    expect(await _columnNames(db, 'test_relay_cursor'), contains('cursor'));
    expect(
      await db.query('peer', where: 'id = ?', whereArgs: ['retained']),
      hasLength(1),
    );
  });

  test(
    'persisted version seven database reopens through version eight upgrade',
    () async {
      final testDatabaseRoot = Directory('build/test-databases');
      await testDatabaseRoot.create(recursive: true);
      final directory = await testDatabaseRoot.createTemp('mirrorline-v7-');
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final path = '${directory.path}/legacy.db';
      final legacy = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: _createVersion7Schema,
        ),
      );
      var legacyClosed = false;
      addTearDown(() async {
        if (!legacyClosed) await legacy.close();
      });
      await legacy.insert('peer', {
        'id': 'legacy',
        'device_name': '',
        'role': 'source',
        'ip': '0',
        'port': 1,
        'key': 'legacy',
        'public_key': '',
        'created_at': 1,
      });
      await legacy.close();
      legacyClosed = true;
      final upgraded = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: AppDatabase.instance.configureDatabase,
          onUpgrade: AppDatabase.instance.upgradeTables,
        ),
      );
      var upgradedClosed = false;
      addTearDown(() async {
        if (!upgradedClosed) await upgraded.close();
      });
      expect(
        (await upgraded.rawQuery('PRAGMA user_version')).single.values.single,
        8,
      );
      expect((await upgraded.query('peer')).single['key'], 'legacy');
      expect(
        (await upgraded.query('local_history_policy')).single['retention_days'],
        30,
      );
      await expectLater(
        upgraded.insert('device_key_version', {
          'user_id': '11111111-1111-4111-8111-111111111111',
          'device_id': '22222222-2222-4222-8222-222222222222',
          'version': 1,
          'signing_public_key': Uint8List.fromList(List<int>.filled(32, 1)),
          'encryption_public_key': Uint8List.fromList(List<int>.filled(32, 2)),
          'fingerprint': Uint8List.fromList(List<int>.filled(32, 3)),
          'status': 'active',
          'created_at': 1,
        }),
        throwsA(isA<DatabaseException>()),
      );
      await upgraded.close();
      upgradedClosed = true;
    },
  );

  test(
    'upgrading from v1 preserves existing rows and adds new columns',
    () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 1),
      );

      // Recreates exactly what v1 shipped with -- deliberately hand-written
      // (not derived from the current createTables) since that's the whole
      // point: proving the *real* upgrade path handles the *actual* old shape.
      await db.execute('''
      CREATE TABLE peer (
        id TEXT PRIMARY KEY,
        role TEXT NOT NULL,
        ip TEXT NOT NULL,
        port INTEGER NOT NULL,
        key TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
      await db.execute('''
      CREATE TABLE call_event (
        id TEXT PRIMARY KEY,
        direction TEXT NOT NULL,
        number TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        encrypted TEXT NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
      await db.execute('''
      CREATE TABLE sms_message (
        id TEXT PRIMARY KEY,
        thread_id TEXT NOT NULL,
        address TEXT NOT NULL,
        body TEXT NOT NULL,
        encrypted TEXT NOT NULL,
        direction TEXT NOT NULL,
        status TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

      await db.insert('peer', {
        'id': 'peer-1',
        'role': 'main',
        'ip': '192.168.1.10',
        'port': 45678,
        'key': 'fake-key-base64',
        'created_at': 1700000000000,
      });
      await db.insert('call_event', {
        'id': 'call-1',
        'direction': 'incoming',
        'number': '+905551112233',
        'timestamp': 1700000000000,
        'encrypted': '',
        'status': 'ringing',
        'created_at': 1700000000000,
      });
      await db.insert('sms_message', {
        'id': 'legacy-sms',
        'thread_id': '',
        'address': 'old-address',
        'body': 'old-body',
        'encrypted': '',
        'direction': 'incoming',
        'status': 'received',
        'timestamp': 1,
        'created_at': 1,
      });

      // Now run the app's real upgrade path, v1 -> current.
      await AppDatabase.instance.upgradeTables(
        db,
        1,
        AppDatabase.schemaVersion,
      );

      expect((await db.query('sms_message')).single['body'], 'old-body');
      expect(await db.query('source_sms_capture'), isEmpty);

      final peers = await db.query('peer');
      expect(peers, hasLength(1));
      expect(peers.first['id'], 'peer-1');
      expect(
        peers.first['ip'],
        '192.168.1.10',
        reason: 'pre-existing data must survive the upgrade',
      );
      expect(
        peers.first['device_name'],
        '',
        reason: 'new column gets its declared default',
      );
      expect(peers.first['public_key'], '');

      final calls = await db.query('call_event');
      expect(calls, hasLength(1));
      expect(calls.first['number'], '+905551112233');
      expect(calls.first['contact_name'], '');

      final peerColumns = await _columnNames(db, 'peer');
      expect(peerColumns, containsAll(['device_name', 'public_key']));
      final callColumns = await _columnNames(db, 'call_event');
      expect(callColumns, contains('contact_name'));
      final smsColumns = await _columnNames(db, 'sms_message');
      expect(smsColumns, contains('contact_name'));
      expect(await db.query('relay_call_observation'), isEmpty);
      expect(await db.query('relay_sms_observation'), isEmpty);

      final knownNetworkColumns = await _columnNames(db, 'known_network');
      expect(
        knownNetworkColumns,
        containsAll(['peer_id', 'subnet_prefix', 'ip', 'port', 'last_seen_at']),
      );

      await db.close();
    },
  );

  test(
    'version seven upgrades directly to current without changing history',
    () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 7,
          singleInstance: false,
          onCreate: _createVersion7Schema,
        ),
      );
      addTearDown(db.close);
      await db.insert('call_event', {
        'id': 'legacy',
        'direction': 'incoming',
        'number': 'old',
        'timestamp': 1,
        'encrypted': '',
        'status': 'ringing',
        'created_at': 1,
      });
      await db.insert('sms_message', {
        'id': 'legacy',
        'thread_id': '',
        'address': 'old',
        'body': 'old',
        'encrypted': '',
        'direction': 'incoming',
        'status': 'received',
        'timestamp': 1,
        'created_at': 1,
      });
      await AppDatabase.instance.upgradeTables(
        db,
        7,
        AppDatabase.schemaVersion,
      );
      expect((await db.query('call_event')).single['number'], 'old');
      expect((await db.query('sms_message')).single['body'], 'old');
      expect(await db.query('relay_call_observation'), isEmpty);
      expect(await db.query('relay_sms_observation'), isEmpty);
    },
  );

  test('upgrading from v2 only adds the columns introduced after it', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 2),
    );

    await db.execute('''
      CREATE TABLE peer (
        id TEXT PRIMARY KEY,
        device_name TEXT NOT NULL DEFAULT "",
        role TEXT NOT NULL,
        ip TEXT NOT NULL,
        port INTEGER NOT NULL,
        key TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE call_event (
        id TEXT PRIMARY KEY, direction TEXT NOT NULL, number TEXT NOT NULL,
        timestamp INTEGER NOT NULL, encrypted TEXT NOT NULL, status TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE sms_message (
        id TEXT PRIMARY KEY, thread_id TEXT NOT NULL, address TEXT NOT NULL,
        body TEXT NOT NULL, encrypted TEXT NOT NULL, direction TEXT NOT NULL,
        status TEXT NOT NULL, timestamp INTEGER NOT NULL, created_at INTEGER NOT NULL
      )
    ''');

    await AppDatabase.instance.upgradeTables(db, 2, AppDatabase.schemaVersion);

    final peerColumns = await _columnNames(db, 'peer');
    expect(peerColumns, contains('public_key'));

    await db.close();
  });

  test('upgrading from v4 preserves the legacy network schema', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 4),
    );

    await db.execute('''
      CREATE TABLE peer (
        id TEXT PRIMARY KEY, device_name TEXT NOT NULL DEFAULT "", role TEXT NOT NULL,
        ip TEXT NOT NULL, port INTEGER NOT NULL, key TEXT NOT NULL,
        public_key TEXT NOT NULL DEFAULT "", created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE call_event (
        id TEXT PRIMARY KEY, direction TEXT NOT NULL, number TEXT NOT NULL,
        contact_name TEXT NOT NULL DEFAULT "", timestamp INTEGER NOT NULL,
        encrypted TEXT NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE sms_message (
        id TEXT PRIMARY KEY, thread_id TEXT NOT NULL, address TEXT NOT NULL,
        contact_name TEXT NOT NULL DEFAULT "", body TEXT NOT NULL, encrypted TEXT NOT NULL,
        direction TEXT NOT NULL, status TEXT NOT NULL, timestamp INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    // known_network doesn't exist yet pre-upgrade -- confirm that, then
    // confirm the real v4->v5 upgrade path creates it.
    expect(await _columnNames(db, 'known_network'), isEmpty);

    final existingHistory = <String, Object>{
      'id': 'synthetic-history',
      'direction': 'incoming',
      'number': '',
      'contact_name': '',
      'timestamp': 1,
      'encrypted': 'synthetic',
      'status': 'completed',
      'created_at': 1,
    };
    await db.insert('call_event', existingHistory);

    await AppDatabase.instance.upgradeTables(db, 4, AppDatabase.schemaVersion);
    expect(await db.query('call_event'), [existingHistory]);

    final knownNetworkColumns = await _columnNames(db, 'known_network');
    expect(
      knownNetworkColumns,
      containsAll(['peer_id', 'subnet_prefix', 'ip', 'port', 'last_seen_at']),
    );

    await db.insert('known_network', {
      'peer_id': 'peer-1',
      'subnet_prefix': '192.168.1',
      'ip': '192.168.1.42',
      'port': 45678,
      'last_seen_at': 1700000000000,
    });
    final rows = await db.query('known_network');
    expect(rows, hasLength(1));
    expect(rows.first['ip'], '192.168.1.42');

    final upgradedSchema = await db.rawQuery(
      'PRAGMA table_info(known_network)',
    );
    await db.close();

    final fresh = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    addTearDown(fresh.close);
    expect(
      await fresh.rawQuery('PRAGMA table_info(known_network)'),
      upgradedSchema,
    );
  });

  test('upgrading from v5 adds the notification_event table', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 5),
    );

    await db.execute('''
      CREATE TABLE peer (
        id TEXT PRIMARY KEY, device_name TEXT NOT NULL DEFAULT "", role TEXT NOT NULL,
        ip TEXT NOT NULL, port INTEGER NOT NULL, key TEXT NOT NULL,
        public_key TEXT NOT NULL DEFAULT "", created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE call_event (
        id TEXT PRIMARY KEY, direction TEXT NOT NULL, number TEXT NOT NULL,
        contact_name TEXT NOT NULL DEFAULT "", timestamp INTEGER NOT NULL,
        encrypted TEXT NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE sms_message (
        id TEXT PRIMARY KEY, thread_id TEXT NOT NULL, address TEXT NOT NULL,
        contact_name TEXT NOT NULL DEFAULT "", body TEXT NOT NULL, encrypted TEXT NOT NULL,
        direction TEXT NOT NULL, status TEXT NOT NULL, timestamp INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE known_network (
        peer_id TEXT NOT NULL, subnet_prefix TEXT NOT NULL, ip TEXT NOT NULL,
        port INTEGER NOT NULL, last_seen_at INTEGER NOT NULL,
        PRIMARY KEY (peer_id, subnet_prefix)
      )
    ''');

    // notification_event doesn't exist yet pre-upgrade -- confirm that,
    // then confirm the real v5->v6 upgrade path creates it.
    expect(await _columnNames(db, 'notification_event'), isEmpty);

    await AppDatabase.instance.upgradeTables(db, 5, AppDatabase.schemaVersion);

    final notificationColumns = await _columnNames(db, 'notification_event');
    expect(
      notificationColumns,
      containsAll([
        'id',
        'native_id',
        'package_name',
        'app_name',
        'title',
        'text',
        'encrypted',
        'timestamp',
        'created_at',
      ]),
    );

    await db.insert('notification_event', {
      'id': 'notif-1',
      'native_id': 'native-key-1',
      'package_name': 'com.example.chat',
      'app_name': 'Chat',
      'title': 'New message',
      'text': 'Hello',
      'encrypted': '',
      'timestamp': 1700000000000,
      'created_at': 1700000000000,
    });
    final rows = await db.query('notification_event');
    expect(rows, hasLength(1));
    expect(rows.first['package_name'], 'com.example.chat');

    await db.close();
  });
}

Future<List<String>> _columnNames(Database db, String table) async {
  final info = await db.rawQuery('PRAGMA table_info($table)');
  return info.map((row) => row['name'] as String).toList();
}

/// Exact schema created by the released v7 [AppDatabase.createTables].
Future<void> _createVersion7Schema(Database db, int _) async {
  await db.execute('''
    CREATE TABLE peer (
      id TEXT PRIMARY KEY, device_name TEXT NOT NULL DEFAULT "",
      role TEXT NOT NULL, ip TEXT NOT NULL, port INTEGER NOT NULL,
      key TEXT NOT NULL, public_key TEXT NOT NULL DEFAULT "",
      created_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE call_event (
      id TEXT PRIMARY KEY, direction TEXT NOT NULL, number TEXT NOT NULL,
      contact_name TEXT NOT NULL DEFAULT "", timestamp INTEGER NOT NULL,
      encrypted TEXT NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE sms_message (
      id TEXT PRIMARY KEY, thread_id TEXT NOT NULL, address TEXT NOT NULL,
      contact_name TEXT NOT NULL DEFAULT "", body TEXT NOT NULL,
      encrypted TEXT NOT NULL, direction TEXT NOT NULL, status TEXT NOT NULL,
      timestamp INTEGER NOT NULL, created_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE offline_queue (
      id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL,
      payload TEXT NOT NULL, dedupe_key TEXT,
      retry_count INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE known_network (
      peer_id TEXT NOT NULL, subnet_prefix TEXT NOT NULL, ip TEXT NOT NULL,
      port INTEGER NOT NULL, last_seen_at INTEGER NOT NULL,
      PRIMARY KEY (peer_id, subnet_prefix)
    )
  ''');
  await db.execute('''
    CREATE TABLE notification_event (
      id TEXT PRIMARY KEY, native_id TEXT NOT NULL, package_name TEXT NOT NULL,
      app_name TEXT NOT NULL DEFAULT "", title TEXT NOT NULL DEFAULT "",
      text TEXT NOT NULL DEFAULT "", encrypted TEXT NOT NULL,
      timestamp INTEGER NOT NULL, created_at INTEGER NOT NULL
    )
  ''');
}
