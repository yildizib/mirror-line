import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/source_sms_capture_dao.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/source_sms_capture_facade.dart';
import 'package:mirrorline/features/sync/service/source_sms_capture_service.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  final key = SecretKey(List.filled(32, 7));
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
  test('encrypted scoped idempotence, isolation, conflict and bound', () async {
    final facade = SourceSmsCaptureFacade(
      SourceSmsCaptureDao(database: db, keyLoader: () async => key),
    );
    Future<bool> capture(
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
    expect(await capture('a', 'one'), isTrue);
    expect(await capture('a', 'one'), isFalse);
    await expectLater(capture('a', 'one', body: 'changed'), throwsStateError);
    expect(await capture('b', 'one'), isTrue);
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
      final dao = SourceSmsCaptureDao(database: db, keyLoader: () async => key);
      var checks = 0;
      await expectLater(
        dao.put(
          user: 'a',
          source: 's',
          event: 'e',
          observedAt: 100,
          payload: utf8.decode(payload('e').encode()),
          current: () => ++checks < 5,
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
        database: db,
        keyLoader: () async => key,
      );
      Future<bool> insert(SourceSmsCaptureDao dao) => dao.put(
        user: 'a',
        source: 's',
        event: 'one',
        observedAt: 100,
        payload: plain,
        current: () => true,
      );
      await insert(normal);
      final racing = SourceSmsCaptureDao(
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
        SourceSmsCaptureDao(database: db, keyLoader: () async => key),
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
      isTrue,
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
    var disk = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    var facade = SourceSmsCaptureFacade(
      SourceSmsCaptureDao(database: disk, keyLoader: () async => key),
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
      SourceSmsCaptureDao(database: disk, keyLoader: () async => key),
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
    await SyncPersistenceDao.forDatabase(disk).resetAllDeviceData();
    expect(await disk.query('source_sms_capture'), isEmpty);
    await disk.close();
  });
}
