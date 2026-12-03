import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/source_sms_capture_dao.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/source_sms_capture_policy.dart';
import 'package:mirrorline/features/sync/facade/source_sms_capture_facade.dart';
import 'package:mirrorline/features/sync/service/source_sms_capture_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  final key = SecretKey(List.filled(32, 7));
  final policy = SourceSmsCapturePolicy(perSource: 20, perDevice: 40);
  RelaySmsIncomingPayload payload(String id, {String body = 'private body'}) =>
      RelaySmsIncomingPayload(
        id: id,
        address: 'private address',
        contactName: '',
        body: body,
        threadId: '',
        timestamp: 100,
        notAfter: 200,
      );
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
  });
  tearDown(() => db.close());
  test('capacity policy rejects invalid bounds', () {
    expect(
      () => SourceSmsCapturePolicy(perSource: 0, perDevice: 1),
      throwsArgumentError,
    );
    expect(
      () => SourceSmsCapturePolicy(perSource: 2, perDevice: 1),
      throwsArgumentError,
    );
    expect(
      () => SourceSmsCapturePolicy(perSource: 1, perDevice: 2147483648),
      throwsArgumentError,
    );
  });
  test('database failure is not reported as capacity', () async {
    final dir = await Directory.current.createTemp('.capture-closed-');
    addTearDown(() => dir.delete(recursive: true));
    final closed = await databaseFactoryFfi.openDatabase(
      '${dir.path}/closed.db',
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    await closed.close();
    final dao = SourceSmsCaptureDao(
      policy: policy,
      database: closed,
      keyLoader: () async => key,
    );
    await expectLater(
      dao.put(
        user: 'a',
        source: 's',
        event: 'one',
        observedAt: 100,
        payload: utf8.decode(payload('one').encode()),
        current: () => true,
      ),
      throwsA(isA<Exception>()),
    );
  });
  test('SQLite busy is an error, not capacity', () async {
    final dir = await Directory.current.createTemp('.capture-busy-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/busy.db';
    final first = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        singleInstance: false,
        onConfigure: AppDatabase.instance.configureDatabase,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    final second = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        singleInstance: false,
        onConfigure: (db) async {
          await AppDatabase.instance.configureDatabase(db);
          await db.execute('PRAGMA busy_timeout = 0');
        },
      ),
    );
    addTearDown(first.close);
    addTearDown(second.close);
    final locked = Completer<void>();
    final release = Completer<void>();
    final holding = first.transaction((txn) async {
      await txn.rawUpdate(
        'UPDATE local_history_policy SET retention_days = 30 WHERE id = 1',
      );
      locked.complete();
      await release.future;
    });
    await locked.future;
    try {
      final dao = SourceSmsCaptureDao(
        policy: policy,
        database: second,
        keyLoader: () async => key,
      );
      await expectLater(
        dao.put(
          user: 'a',
          source: 's',
          event: 'one',
          observedAt: 100,
          payload: utf8.decode(payload('one').encode()),
          current: () => true,
        ),
        throwsA(isA<Exception>()),
      );
    } finally {
      release.complete();
      await holding;
    }
    expect(await second.query('source_sms_capture'), isEmpty);
  });
  test(
    'post-commit lease loss fails closed but cannot undo committed row',
    () async {
      final dao = SourceSmsCaptureDao(
        policy: policy,
        database: db,
        keyLoader: () async => key,
      );
      var checks = 0;
      await expectLater(
        dao.put(
          user: 'a',
          source: 's',
          event: 'one',
          observedAt: 100,
          payload: utf8.decode(payload('one').encode()),
          current: () => ++checks < 8,
        ),
        throwsStateError,
      );
      expect((await db.query('source_sms_capture')).length, 1);
      expect(
        await dao.put(
          user: 'a',
          source: 's',
          event: 'one',
          observedAt: 100,
          payload: utf8.decode(payload('one').encode()),
          current: () => true,
        ),
        SourceSmsCaptureResult.idempotent,
      );
    },
  );
  test(
    'full source and device preserve duplicate and conflict semantics',
    () async {
      final dao = SourceSmsCaptureDao(
        policy: SourceSmsCapturePolicy(perSource: 1, perDevice: 2),
        database: db,
        keyLoader: () async => key,
      );
      final facade = SourceSmsCaptureFacade(dao);
      Future<SourceSmsCaptureResult> save(
        String owner,
        String id, {
        String body = 'private body',
      }) => facade.capture(
        user: owner,
        source: 'source',
        eventId: id,
        payload: payload(id, body: body),
        current: () => true,
      );
      expect(await save('a', 'one'), SourceSmsCaptureResult.created);
      expect(await save('a', 'two'), SourceSmsCaptureResult.capacityReached);
      expect(await save('a', 'one'), SourceSmsCaptureResult.idempotent);
      await expectLater(save('a', 'one', body: 'conflict'), throwsStateError);
      expect(await save('b', 'two'), SourceSmsCaptureResult.created);
      expect(await save('c', 'three'), SourceSmsCaptureResult.capacityReached);
      expect((await db.query('source_sms_capture')).length, 2);
      await db.update(
        'source_sms_capture',
        {'encrypted_payload': 'v1:bad'},
        where: 'owner_user_id = ?',
        whereArgs: ['a'],
      );
      await expectLater(save('a', 'one'), throwsStateError);
    },
  );
  test(
    'two SQLite connections cannot admit two events into last slot',
    () async {
      final dir = await Directory.current.createTemp('.capture-race-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/race.db';
      final first = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          singleInstance: false,
          onConfigure: AppDatabase.instance.configureDatabase,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      final second = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          singleInstance: false,
          onConfigure: AppDatabase.instance.configureDatabase,
        ),
      );
      addTearDown(first.close);
      addTearDown(second.close);
      final bounded = SourceSmsCapturePolicy(perSource: 1, perDevice: 1);
      Future<SourceSmsCaptureResult> save(Database database, String id) =>
          SourceSmsCaptureFacade(
            SourceSmsCaptureDao(
              policy: bounded,
              database: database,
              keyLoader: () async => key,
            ),
          ).capture(
            user: 'a',
            source: 's',
            eventId: id,
            payload: payload(id),
            current: () => true,
          );
      Future<({String id, SourceSmsCaptureResult? result, Object? error})>
      attempt(Database database, String id) async {
        try {
          return (id: id, result: await save(database, id), error: null);
        } on DatabaseException catch (error) {
          return (id: id, result: null, error: error);
        }
      }

      final results = await Future.wait([
        attempt(first, 'one'),
        attempt(second, 'two'),
      ]);
      expect(
        results.where((r) => r.result == SourceSmsCaptureResult.created),
        hasLength(1),
      );
      final other = results.singleWhere(
        (r) => r.result != SourceSmsCaptureResult.created,
      );
      if (other.error != null) {
        expect(other.error.toString().toLowerCase(), contains('locked'));
        expect(
          await save(other.id == 'one' ? first : second, other.id),
          SourceSmsCaptureResult.capacityReached,
        );
      } else {
        expect(other.result, SourceSmsCaptureResult.capacityReached);
      }
      expect((await first.query('source_sms_capture')).length, 1);
    },
  );
  test('encrypted scoped idempotence, isolation, conflict and bound', () async {
    final facade = SourceSmsCaptureFacade(
      SourceSmsCaptureDao(
        policy: policy,
        database: db,
        keyLoader: () async => key,
      ),
    );
    Future<SourceSmsCaptureResult> capture(
      String user,
      String event, {
      String body = 'private body',
    }) => facade.capture(
      user: user,
      source: 'source',
      eventId: event,
      payload: payload(event, body: body),
      current: () => true,
    );
    expect(await capture('a', 'one'), SourceSmsCaptureResult.created);
    expect(await capture('a', 'one'), SourceSmsCaptureResult.idempotent);
    await expectLater(capture('a', 'one', body: 'changed'), throwsStateError);
    expect(await capture('b', 'one'), SourceSmsCaptureResult.created);
    final rows = await db.query('source_sms_capture');
    expect(rows.toString(), isNot(contains('private body')));
    expect(rows.toString(), isNot(contains('private address')));
    expect(
      (await facade.read(
        user: 'a',
        source: 'source',
        limit: 1,
        current: () => true,
      )).single.id,
      'one',
    );
    await expectLater(
      facade.read(user: 'a', source: 'source', limit: 51, current: () => true),
      throwsArgumentError,
    );
    final wrong = SourceSmsCaptureFacade(
      SourceSmsCaptureDao(
        policy: policy,
        database: db,
        keyLoader: () async => SecretKey(List.filled(32, 8)),
      ),
    );
    await expectLater(
      wrong.read(user: 'a', source: 'source', limit: 1, current: () => true),
      throwsStateError,
    );
    await db.update(
      'source_sms_capture',
      {'encrypted_payload': rows.last['encrypted_payload']},
      where: 'owner_user_id = ?',
      whereArgs: ['a'],
    );
    await expectLater(
      facade.read(user: 'a', source: 'source', limit: 1, current: () => true),
      throwsStateError,
    );
    final mismatched = jsonEncode({
      'version': 1,
      'user': 'a',
      'source': 'source',
      'event': 'one',
      'observedAt': 100,
      'payload': utf8.decode(payload('other').encode()),
    });
    await db.update(
      'source_sms_capture',
      {'encrypted_payload': await LocalStorageCrypto.encrypt(key, mismatched)},
      where: 'owner_user_id = ?',
      whereArgs: ['a'],
    );
    await expectLater(
      facade.read(user: 'a', source: 'source', limit: 1, current: () => true),
      throwsStateError,
    );
  });
  test('withdrawal during encryption prevents write', () async {
    final started = Completer<void>();
    final finish = Completer<void>();
    var current = true;
    final dao = SourceSmsCaptureDao(
      policy: policy,
      database: db,
      keyLoader: () async => key,
      encrypt: (key, plain) async {
        started.complete();
        await finish.future;
        return LocalStorageCrypto.encrypt(key, plain);
      },
    );
    final write = dao.put(
      user: 'a',
      source: 's',
      event: 'e',
      observedAt: 100,
      payload: utf8.decode(payload('e').encode()),
      current: () => current,
    );
    await started.future;
    current = false;
    finish.complete();
    await expectLater(write, throwsStateError);
    expect(await db.query('source_sms_capture'), isEmpty);
  });
  test('upgrade from v18 preserves legacy SMS and starts empty', () async {
    final directory = await Directory.current.createTemp('.capture-v18-');
    addTearDown(() => directory.delete(recursive: true));
    final old = await databaseFactoryFfi.openDatabase(
      '${directory.path}/upgrade.db',
      options: OpenDatabaseOptions(
        version: 18,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    addTearDown(old.close);
    expect(await old.getVersion(), 18);
    expect(
      await old.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'source_sms_capture'",
      ),
      isEmpty,
    );
    await old.insert('sms_message', {
      'id': 'legacy',
      'thread_id': '',
      'address': '',
      'contact_name': '',
      'body': 'old',
      'encrypted': '',
      'direction': 'incoming',
      'status': 'received',
      'timestamp': 1,
      'created_at': 1,
    });
    await AppDatabase.instance.upgradeTables(old, 18, 19);
    expect(await old.query('source_sms_capture'), isEmpty);
    expect((await old.query('sms_message')).single['body'], 'old');
  });
  test(
    'late transaction fence rolls back and old account generation stays stale',
    () async {
      final dao = SourceSmsCaptureDao(
        policy: policy,
        database: db,
        keyLoader: () async => key,
      );
      var checks = 0;
      await expectLater(
        dao.put(
          user: 'a',
          source: 's',
          event: 'e',
          observedAt: 100,
          payload: utf8.decode(payload('e').encode()),
          current: () => ++checks < 7,
        ),
        throwsStateError,
      );
      expect(await db.query('source_sms_capture'), isEmpty);
      var generation = 1;
      final captured = generation;
      generation++;
      generation++;
      await expectLater(
        dao.put(
          user: 'a',
          source: 's',
          event: 'e',
          observedAt: 100,
          payload: utf8.decode(payload('e').encode()),
          current: () => generation == captured,
        ),
        throwsStateError,
      );
      expect(await db.query('source_sms_capture'), isEmpty);
    },
  );
  test(
    'read and duplicate fail when row disappears during decryption',
    () async {
      final plain = utf8.decode(payload('one').encode());
      final normal = SourceSmsCaptureDao(
        policy: policy,
        database: db,
        keyLoader: () async => key,
      );
      Future<SourceSmsCaptureResult> insert(SourceSmsCaptureDao dao) => dao.put(
        user: 'a',
        source: 's',
        event: 'one',
        observedAt: 100,
        payload: plain,
        current: () => true,
      );
      await insert(normal);
      final racing = SourceSmsCaptureDao(
        policy: policy,
        database: db,
        keyLoader: () async => key,
        decrypt: (key, cipher) async {
          final result = await LocalStorageCrypto.decrypt(key, cipher);
          await db.delete('source_sms_capture');
          return result;
        },
      );
      await expectLater(
        racing.read(user: 'a', source: 's', limit: 1, current: () => true),
        throwsStateError,
      );
      await insert(normal);
      await expectLater(insert(racing), throwsStateError);
    },
  );

  test('service requires its current SMS consent lease', () async {
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('a', 's', 'm', 'session'),
    );
    addTearDown(consent.dispose);
    consent.foreground(true);
    expect(await consent.grant(SourcePurpose.smsObservation), isTrue);
    final lease = consent.capture(SourcePurpose.smsObservation)!;
    final service = SourceSmsCaptureService(
      SourceSmsCaptureFacade(
        SourceSmsCaptureDao(
          policy: SourceSmsCapturePolicy(perSource: 1, perDevice: 1),
          database: db,
          keyLoader: () async => key,
        ),
      ),
      consent,
    );
    expect(
      await service.capture(
        lease: lease,
        eventId: 'one',
        payload: payload('one'),
        current: () => true,
      ),
      SourceSmsCaptureResult.created,
    );
    expect(
      await service.capture(
        lease: lease,
        eventId: 'one',
        payload: payload('one'),
        current: () => true,
      ),
      SourceSmsCaptureResult.idempotent,
    );
    expect(
      await service.capture(
        lease: lease,
        eventId: 'two',
        payload: payload('two'),
        current: () => true,
      ),
      SourceSmsCaptureResult.capacityReached,
    );
    consent.withdraw(SourcePurpose.smsObservation);
    await expectLater(
      service.capture(
        lease: lease,
        eventId: 'two',
        payload: payload('two'),
        current: () => true,
      ),
      throwsStateError,
    );
    expect((await db.query('source_sms_capture')).length, 1);
  });
  test('capture survives reopen and full reset removes it', () async {
    final dir = await Directory.current.createTemp('.capture-test-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/capture.db';
    final bounded = SourceSmsCapturePolicy(perSource: 1, perDevice: 1);
    var disk = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    var facade = SourceSmsCaptureFacade(
      SourceSmsCaptureDao(
        policy: bounded,
        database: disk,
        keyLoader: () async => key,
      ),
    );
    await facade.capture(
      user: 'a',
      source: 's',
      eventId: 'one',
      payload: payload('one'),
      current: () => true,
    );
    await disk.close();
    disk = await databaseFactoryFfi.openDatabase(path);
    facade = SourceSmsCaptureFacade(
      SourceSmsCaptureDao(
        policy: bounded,
        database: disk,
        keyLoader: () async => key,
      ),
    );
    expect(
      (await facade.read(
        user: 'a',
        source: 's',
        limit: 50,
        current: () => true,
      )).single.id,
      'one',
    );
    expect(
      await facade.capture(
        user: 'a',
        source: 's',
        eventId: 'two',
        payload: payload('two'),
        current: () => true,
      ),
      SourceSmsCaptureResult.capacityReached,
    );
    await SyncPersistenceDao.forDatabase(disk).resetAllDeviceData();
    expect(await disk.query('source_sms_capture'), isEmpty);
    await disk.close();
  });
}
