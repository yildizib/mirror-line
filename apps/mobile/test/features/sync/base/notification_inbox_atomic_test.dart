import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const user = '11111111-1111-4111-8111-111111111111';
  const source = '22222222-2222-4222-8222-222222222222';
  const main = '33333333-3333-4333-8333-333333333333';
  const message = '44444444-4444-4444-8444-444444444444';
  const otherMessage = '55555555-5555-4555-8555-555555555555';
  final now = DateTime.utc(2026, 1, 10);
  late Database db;
  late SyncPersistenceDao dao;
  late NotificationEventDao notifications;
  Uint8List bytes(int length, [int value = 1]) =>
      Uint8List.fromList(List.filled(length, value));

  RelayEnvelopeRecord row({
    String id = message,
    String direction = 'inbox',
    String recipient = main,
    String type = 'mirrorline.notification.v1',
    int digest = 1,
    DateTime? expiry,
  }) => RelayEnvelopeRecord(
    direction: direction,
    messageId: id,
    protocolVersion: 1,
    messageType: type,
    senderUserId: user,
    senderDeviceId: source,
    recipientUserId: user,
    recipientDeviceId: recipient,
    senderKeyVersion: 1,
    recipientKeyVersion: 1,
    nonce: bytes(12),
    ciphertext: bytes(16),
    signature: bytes(64),
    digest: bytes(32, digest),
    createdAt: now,
    acceptedAt: now,
    expiresAt: expiry ?? now.add(const Duration(days: 7)),
  );

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.instance.configureDatabase,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    dao = SyncPersistenceDao.forDatabase(db, clock: () => now);
    notifications = NotificationEventDao.forDatabase(db);
    for (final device in [source, main]) {
      await dao.saveServerIdentity(user, device);
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
    }
  });
  tearDown(() => db.close());

  Future<Map<String, Object?>> values() => notifications.encryptForStorage(
    NotificationEvent(
      id: message,
      nativeId: 'secret-native',
      packageName: 'com.private.app',
      appName: 'Private App',
      title: 'Private title',
      text: 'Private text',
      encrypted: '',
      timestamp: now,
      createdAt: now,
    ),
  );

  test('commit is atomic, encrypted, scoped and duplicate-safe', () async {
    final record = row();
    final encrypted = await values();
    expect(await dao.storeEnvelope(record), ReplayDisposition.accepted);
    expect(
      await dao.completeNotificationInbox(record, encrypted),
      ReplayDisposition.accepted,
    );
    expect(
      await dao.completeNotificationInbox(record, encrypted),
      ReplayDisposition.idempotent,
    );
    expect(await dao.completedReplay(record), isTrue);
    expect(await db.query('relay_envelope'), isEmpty);
    final stored = (await db.query('notification_event')).single;
    for (final field in [
      'native_id',
      'package_name',
      'app_name',
      'title',
      'text',
    ]) {
      expect(LocalStorageCrypto.isEncrypted(stored[field]! as String), isTrue);
    }
    expect(stored['id'], startsWith('relay:'));
    const scopeA = NotificationHistoryScope(userId: user, deviceId: main);
    const scopeB = NotificationHistoryScope(
      userId: '77777777-7777-4777-8777-777777777777',
      deviceId: source,
    );
    const otherDevice = NotificationHistoryScope(
      userId: user,
      deviceId: source,
    );
    expect(stored['owner_user_id'], user);
    expect(stored['owner_device_id'], main);
    expect(await notifications.getAll(), isEmpty);
    expect(await notifications.getAll(scope: scopeB), isEmpty);
    expect(await notifications.getAll(scope: otherDevice), isEmpty);
    expect(await notifications.getRecent(limit: 10, scope: scopeB), isEmpty);
    expect(
      await notifications.getOlder(limit: 10, offset: 0, scope: scopeB),
      isEmpty,
    );
    await notifications.delete(stored['id']! as String, scope: scopeB);
    expect(
      (await notifications.getAll(scope: scopeA)).single.text,
      'Private text',
    );
    expect(
      (await notifications.getRecent(limit: 10, scope: scopeA)),
      hasLength(1),
    );
    expect(
      (await notifications.getOlder(limit: 10, offset: 0, scope: scopeA)),
      hasLength(1),
    );
    expect(
      await dao.completeNotificationInbox(row(digest: 2), encrypted),
      ReplayDisposition.conflict,
    );
    expect(
      await dao.completeNotificationInbox(row(recipient: source), encrypted),
      ReplayDisposition.conflict,
    );
    expect(await db.query('notification_event'), hasLength(1));
  });

  test('v10 upgrade preserves ownerless existing history', () async {
    final old = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 10,
        singleInstance: false,
        onCreate: (db, _) async {
          await db.execute("""CREATE TABLE notification_event (
            id TEXT PRIMARY KEY, native_id TEXT NOT NULL,
            package_name TEXT NOT NULL, app_name TEXT NOT NULL,
            title TEXT NOT NULL, text TEXT NOT NULL, encrypted TEXT NOT NULL,
            timestamp INTEGER NOT NULL, created_at INTEGER NOT NULL
          )""");
        },
      ),
    );
    addTearDown(old.close);
    await old.insert('notification_event', {
      'id': 'legacy',
      'native_id': '',
      'package_name': '',
      'app_name': '',
      'title': '',
      'text': '',
      'encrypted': '',
      'timestamp': 1,
      'created_at': 1,
    });
    await AppDatabase.instance.upgradeTables(old, 10, 11);
    final legacy = (await old.query('notification_event')).single;
    expect(legacy['id'], 'legacy');
    expect(legacy['owner_user_id'], isNull);
    expect(legacy['owner_device_id'], isNull);
    final oldDao = NotificationEventDao.forDatabase(old);
    const scope = NotificationHistoryScope(userId: user, deviceId: main);
    expect(await oldDao.getAll(scope: scope), hasLength(1));
    expect(await oldDao.getAll(), hasLength(1));
  });

  test('failed session fence rolls back event and replay', () async {
    final record = row();
    await dao.storeEnvelope(record);
    var checks = 0;
    await expectLater(
      dao.completeNotificationInbox(
        record,
        await values(),
        beforeCommit: () async {
          if (++checks == 2) throw StateError('session changed');
        },
      ),
      throwsStateError,
    );
    expect(await db.query('notification_event'), isEmpty);
    expect(await db.query('replay_tombstone'), isEmpty);
    expect(await db.query('relay_envelope'), hasLength(1));
  });

  test('failure writing replay rolls back event and retains inbox', () async {
    final record = row();
    await dao.storeEnvelope(record);
    await db.execute(
      "CREATE TRIGGER fail_replay BEFORE INSERT ON replay_tombstone BEGIN SELECT RAISE(ABORT, 'injected'); END",
    );
    await expectLater(
      dao.completeNotificationInbox(record, await values()),
      throwsA(isA<DatabaseException>()),
    );
    expect(await db.query('notification_event'), isEmpty);
    expect(await db.query('replay_tombstone'), isEmpty);
    expect(await db.query('relay_envelope'), hasLength(1));
    await db.execute('DROP TRIGGER fail_replay');
    expect(
      await dao.completeNotificationInbox(record, await values()),
      ReplayDisposition.accepted,
    );
  });

  test(
    'unadmitted, wrong recipient, claimed and plaintext fail closed',
    () async {
      final record = row();
      final encrypted = await values();
      expect(
        await dao.completeNotificationInbox(record, encrypted),
        ReplayDisposition.conflict,
      );
      await dao.storeEnvelope(record);
      expect(
        await dao.completeNotificationInbox(row(recipient: source), encrypted),
        ReplayDisposition.conflict,
      );
      expect(
        await dao.completeNotificationInbox(row(digest: 2), encrypted),
        ReplayDisposition.conflict,
      );
      final plaintext = {...encrypted, 'text': 'private'};
      await expectLater(
        dao.completeNotificationInbox(record, plaintext),
        throwsArgumentError,
      );
      expect(await dao.claimInboxDispatch(record), isTrue);
      expect(
        await dao.completeNotificationInbox(record, encrypted),
        ReplayDisposition.conflict,
      );
      expect(await db.query('notification_event'), isEmpty);
    },
  );

  test(
    'purge touches only scoped product outbox and preserves tombstones',
    () async {
      await dao.storeEnvelope(row(direction: 'outbox'));
      await dao.storeEnvelope(
        row(id: otherMessage, direction: 'outbox', type: 'other'),
      );
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': '66666666-6666-4666-8666-666666666666',
        'digest': bytes(32),
        'accepted_at': now.millisecondsSinceEpoch,
      });
      expect(
        await dao.discardNotificationOutbox(
          userId: user,
          deviceId: source,
          messageIds: {},
        ),
        0,
      );
      expect(
        await dao.discardNotificationOutbox(userId: user, deviceId: main),
        0,
      );
      expect(
        await dao.discardNotificationOutbox(
          userId: user,
          deviceId: source,
          messageIds: {message},
        ),
        1,
      );
      expect(
        (await db.query('relay_envelope')).single['message_type'],
        'other',
      );
      expect(await db.query('replay_tombstone'), hasLength(1));
    },
  );
}
