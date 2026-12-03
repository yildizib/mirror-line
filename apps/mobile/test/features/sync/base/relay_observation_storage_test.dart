import 'dart:typed_data';
import 'dart:convert';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const user = '11111111-1111-4111-8111-111111111111';
  const source = '22222222-2222-4222-8222-222222222222';
  const main = '33333333-3333-4333-8333-333333333333';
  const id = '44444444-4444-4444-8444-444444444444';
  final now = DateTime.utc(2026);
  Uint8List bytes(int n, [int x = 1]) => Uint8List.fromList(List.filled(n, x));
  RelayEnvelopeRecord row({
    String type = 'mirrorline.call.incoming.v1',
    int digest = 1,
    String recipient = main,
    DateTime? expiry,
  }) => RelayEnvelopeRecord(
    direction: 'inbox',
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
  late Database db;
  late SyncPersistenceDao dao;
  late DateTime clock;
  final localKey = SecretKey(List.filled(32, 7));
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.instance.configureDatabase,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    clock = now;
    dao = SyncPersistenceDao.forDatabase(
      db,
      clock: () => clock,
      keyLoader: () async => localKey,
    );
    for (final device in [source, main]) {
      await dao.saveServerIdentity(user, device);
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32),
        fingerprint: bytes(32),
        status: DeviceKeyStatus.active,
      );
    }
  });
  tearDown(() => db.close());
  test(
    'real local encryption precedes projection and revocation prevents commit',
    () async {
      final value = row();
      final payload = utf8.decode(
        const RelayCallObservation(
          callId: 'id',
          number: 'private observation',
          contactName: '',
          observedAt: 1,
          notAfter: 2,
        ).encode(),
      );
      await dao.storeEnvelope(value);
      var checks = 0;
      await expectLater(
        dao.encryptAndCompleteRelayObservation(
          value,
          validatedPayload: payload,
          observedAt: 1,
          admissionCurrent: () => true,
          beforeCommit: () async {
            if (++checks == 2) throw StateError('consent withdrawn');
          },
        ),
        throwsStateError,
      );
      expect(await db.query('relay_call_observation'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
      expect(await db.query('relay_envelope'), hasLength(1));
      expect(
        await dao.encryptAndCompleteRelayObservation(
          value,
          validatedPayload: payload,
          observedAt: 1,
          beforeCommit: () async {
            await db.query('relay_envelope');
          },
          admissionCurrent: () => true,
        ),
        ReplayDisposition.accepted,
      );
      final saved =
          (await dao.relayObservations(
                userId: user,
                deviceId: main,
                calls: true,
              )).single['encrypted_payload']!
              as String;
      expect(saved, isNot(contains('private observation')));
      expect(
        StoredRelayObservation.decode(
          (await LocalStorageCrypto.decrypt(localKey, saved))!,
        ).payload,
        payload,
      );
    },
  );
  test(
    'SMS projection wrapper binds owner, sender and message metadata',
    () async {
      final value = row(type: RelaySmsIncomingPayload.messageType);
      final payload = utf8.decode(
        const RelaySmsIncomingPayload(
          id: 'sms',
          address: 'private',
          contactName: '',
          body: 'text',
          threadId: '',
          timestamp: 1,
          notAfter: 2,
        ).encode(),
      );
      await dao.storeEnvelope(value);
      expect(
        await dao.encryptAndCompleteRelayObservation(
          value,
          validatedPayload: payload,
          observedAt: 1,
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        ReplayDisposition.accepted,
      );
      final encrypted =
          (await dao.relayObservations(
                userId: user,
                deviceId: main,
                calls: false,
              )).single['encrypted_payload']
              as String;
      final wrapper = StoredRelayObservation.decode(
        (await LocalStorageCrypto.decrypt(localKey, encrypted))!,
      );
      expect(wrapper.ownerUserId, user);
      expect(wrapper.ownerDeviceId, main);
      expect(wrapper.senderUserId, user);
      expect(wrapper.senderDeviceId, source);
      expect(wrapper.messageId, value.messageId);
      expect(wrapper.payload, payload);
    },
  );
  test('v12 upgrade adds empty tables without changing legacy rows', () async {
    final old = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 12,
        singleInstance: false,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    addTearDown(old.close);
    expect(
      await old.rawQuery(
        "SELECT name FROM sqlite_master WHERE name = 'relay_call_observation'",
      ),
      isEmpty,
    );
    await old.insert('call_event', {
      'id': 'legacy',
      'direction': 'incoming',
      'number': 'old',
      'contact_name': '',
      'timestamp': 1,
      'encrypted': '',
      'status': 'ringing',
      'created_at': 1,
    });
    await old.insert('sms_message', {
      'id': 'legacy',
      'thread_id': '',
      'address': 'old',
      'contact_name': '',
      'body': 'old',
      'encrypted': '',
      'direction': 'incoming',
      'status': 'received',
      'timestamp': 1,
      'created_at': 1,
    });
    await AppDatabase.instance.upgradeTables(old, 12, 13);
    expect((await old.query('call_event')).single['number'], 'old');
    expect((await old.query('sms_message')).single['body'], 'old');
    expect(await old.query('relay_call_observation'), isEmpty);
    expect(await old.query('relay_sms_observation'), isEmpty);
  });
  for (final type in [
    'mirrorline.call.incoming.v1',
    'mirrorline.sms.incoming.v1',
  ]) {
    test('atomic scoped projection and replay for $type', () async {
      final value = row(type: type);
      expect(await dao.storeEnvelope(value), ReplayDisposition.accepted);
      var checks = 0;
      bool guard() {
        checks++;
        return true;
      }

      expect(
        await dao.completeRelayObservation(
          value,
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          admissionCurrent: guard,
        ),
        ReplayDisposition.accepted,
      );
      expect(checks, 4);
      final rows = await dao.relayObservations(
        userId: user,
        deviceId: main,
        calls: type.contains('.call.'),
      );
      expect(rows, hasLength(1));
      expect(rows.single['encrypted_payload'], 'v1:opaque');
      expect(
        await dao.relayObservations(
          userId: user,
          deviceId: source,
          calls: type.contains('.call.'),
        ),
        isEmpty,
      );
      expect(await db.query('relay_envelope'), isEmpty);
      expect(await db.query('replay_tombstone'), hasLength(1));
      expect(
        await dao.completeRelayObservation(
          value,
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          admissionCurrent: guard,
        ),
        ReplayDisposition.idempotent,
      );
      await expectLater(
        dao.completeRelayObservation(
          value,
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          admissionCurrent: () => false,
        ),
        throwsStateError,
      );
      expect(
        await dao.completeRelayObservation(
          row(type: type, digest: 2),
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          admissionCurrent: guard,
        ),
        ReplayDisposition.conflict,
      );
    });
  }
  for (final failAt in [1, 2, 3, 4]) {
    test('guard failure at $failAt rolls back and retains envelope', () async {
      final value = row();
      await dao.storeEnvelope(value);
      var checks = 0;
      await expectLater(
        dao.completeRelayObservation(
          value,
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          admissionCurrent: () => ++checks != failAt,
        ),
        throwsStateError,
      );
      expect(await db.query('relay_call_observation'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
      expect(await db.query('relay_envelope'), hasLength(1));
    });
  }
  test('throwing admission guard rolls back a projection insert', () async {
    final value = row();
    await dao.storeEnvelope(value);
    var checks = 0;
    await expectLater(
      dao.completeRelayObservation(
        value,
        encryptedPayload: 'v1:opaque',
        observedAt: 1,
        admissionCurrent: () {
          if (++checks == 3) throw StateError('session changed');
          return true;
        },
      ),
      throwsStateError,
    );
    expect(await db.query('relay_call_observation'), isEmpty);
    expect(await db.query('replay_tombstone'), isEmpty);
    expect(await db.query('relay_envelope'), hasLength(1));
  });
  test('rejects plaintext and conflicting target or expired inbox', () async {
    final value = row();
    await dao.storeEnvelope(value);
    await expectLater(
      dao.completeRelayObservation(
        value,
        encryptedPayload: 'plaintext',
        observedAt: 1,
        admissionCurrent: () => true,
      ),
      throwsArgumentError,
    );
    await expectLater(
      dao.completeRelayObservation(
        value,
        encryptedPayload: 'v1:opaque',
        observedAt: 8640000000000001,
        admissionCurrent: () => true,
      ),
      throwsArgumentError,
    );
    await expectLater(
      dao.completeRelayObservation(
        row(recipient: source),
        encryptedPayload: 'v1:opaque',
        observedAt: 1,
        admissionCurrent: () => true,
      ),
      throwsArgumentError,
    );
    clock = now.add(const Duration(days: 7));
    expect(
      await dao.completeRelayObservation(
        value,
        encryptedPayload: 'v1:opaque',
        observedAt: 1,
        admissionCurrent: () => true,
      ),
      ReplayDisposition.conflict,
    );
    expect(await db.query('relay_call_observation'), isEmpty);
  });

  test(
    'bounded keyset pages tie-break equal timestamps without crossing owners',
    () async {
      const otherUser = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      const id2 = '55555555-5555-4555-8555-555555555555';
      const sender2 = '66666666-6666-4666-8666-666666666666';
      Future<void> seed(
        String owner,
        String recipient,
        String sender,
        String message,
      ) => db.insert('relay_call_observation', {
        'owner_user_id': owner,
        'owner_device_id': recipient,
        'sender_user_id': owner,
        'sender_device_id': sender,
        'message_id': message,
        'encrypted_payload': 'v1:opaque',
        'observed_at': 100,
      });
      await seed(user, main, source, id);
      await seed(user, main, source, id2);
      await seed(user, main, sender2, id);
      await seed(user, source, sender2, id);
      await seed(otherUser, main, sender2, id);
      final seen = <String>[];
      RelayObservationCursor? cursor;
      for (var i = 0; i < 4; i++) {
        final page = await dao.relayObservations(
          userId: user,
          deviceId: main,
          calls: true,
          limit: 1,
          before: cursor,
        );
        if (page.isEmpty) break;
        final row = page.single;
        seen.add('${row['sender_device_id']}:${row['message_id']}');
        cursor = RelayObservationCursor(
          observedAt: row['observed_at']! as int,
          senderDeviceId: row['sender_device_id']! as String,
          messageId: row['message_id']! as String,
        );
      }
      expect(seen, ['$sender2:$id', '$source:$id2', '$source:$id']);
      final foreignCursorPage = await dao.relayObservations(
        userId: otherUser,
        deviceId: main,
        calls: true,
        before: const RelayObservationCursor(
          observedAt: 101,
          senderDeviceId: source,
          messageId: id,
        ),
      );
      expect(foreignCursorPage, hasLength(1));
      expect(foreignCursorPage.single['owner_user_id'], otherUser);
      expect(
        await dao.relayObservations(
          userId: user,
          deviceId: source,
          calls: true,
        ),
        hasLength(1),
      );
      expect(
        await dao.relayObservations(
          userId: otherUser,
          deviceId: main,
          calls: true,
        ),
        hasLength(1),
      );
      for (final limit in [0, 101]) {
        await expectLater(
          dao.relayObservations(
            userId: user,
            deviceId: main,
            calls: true,
            limit: limit,
          ),
          throwsArgumentError,
        );
      }
    },
  );

  test(
    'owner purge retains other owners and full device reset clears all',
    () async {
      const otherUser = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      Future<void> seed(
        String table,
        String owner,
        String recipient,
        String message,
        int at,
      ) => db.insert(table, {
        'owner_user_id': owner,
        'owner_device_id': recipient,
        'sender_user_id': owner,
        'sender_device_id': source,
        'message_id': message,
        'encrypted_payload': 'v1:opaque',
        'observed_at': at,
      });
      const id2 = '55555555-5555-4555-8555-555555555555';
      for (final table in ['relay_call_observation', 'relay_sms_observation']) {
        await seed(table, user, main, id, 100);
        await seed(table, user, main, id2, 200);
        await seed(table, user, source, id, 100);
        await seed(table, otherUser, main, id, 100);
      }
      await db.insert('call_event', {
        'id': 'legacy',
        'direction': 'incoming',
        'number': 'old',
        'timestamp': 1,
        'encrypted': '',
        'status': 'ringing',
        'created_at': 1,
      });
      expect(await dao.scopedHistoryRecordCount(user, main), 0);
      expect(await dao.historyRecordCount(), 1);
      expect(
        await dao.deleteRelayObservations(
          userId: user,
          deviceId: main,
          beforeOrAt: DateTime.fromMillisecondsSinceEpoch(100),
          beforeCommit: () async {},
        ),
        2,
      );
      expect(
        await dao.relayObservations(userId: user, deviceId: main, calls: true),
        hasLength(1),
      );
      expect(
        await dao.relayObservations(
          userId: user,
          deviceId: source,
          calls: true,
        ),
        hasLength(1),
      );
      expect(
        await dao.relayObservations(
          userId: otherUser,
          deviceId: main,
          calls: false,
        ),
        hasLength(1),
      );
      expect(await db.query('call_event'), hasLength(1));
      expect(await dao.scopedHistoryRecordCount(user, main), 0);
      await expectLater(
        dao.deleteRelayObservations(
          userId: user,
          deviceId: main,
          beforeCommit: () async => throw StateError('stale'),
        ),
        throwsStateError,
      );
      expect(
        await dao.relayObservations(userId: user, deviceId: main, calls: true),
        hasLength(1),
      );
      var checks = 0;
      await expectLater(
        dao.deleteRelayObservations(
          userId: user,
          deviceId: main,
          beforeCommit: () async {
            if (++checks == 2) throw StateError('session changed');
          },
        ),
        throwsStateError,
      );
      expect(
        await dao.relayObservations(userId: user, deviceId: main, calls: true),
        hasLength(1),
      );
      expect(await dao.clearScopedHistory(user, main), 0);
      expect(await dao.scopedHistoryRecordCount(user, main), 0);
      expect(
        await dao.relayObservations(
          userId: otherUser,
          deviceId: main,
          calls: true,
        ),
        hasLength(1),
      );
      expect(await dao.resetAllDeviceHistory(), 7);
      expect(await db.query('relay_call_observation'), isEmpty);
      expect(await db.query('relay_sms_observation'), isEmpty);
      expect(await db.query('call_event'), isEmpty);
    },
  );

  test(
    'existing history policy and clear never delete relay projections',
    () async {
      for (final table in ['relay_call_observation', 'relay_sms_observation']) {
        for (final (recipient, at) in [
          (main, now.subtract(const Duration(days: 31)).millisecondsSinceEpoch),
          (
            source,
            now.subtract(const Duration(days: 31)).millisecondsSinceEpoch,
          ),
          (main, now.millisecondsSinceEpoch),
        ]) {
          await db.insert(table, {
            'owner_user_id': user,
            'owner_device_id': recipient,
            'sender_user_id': user,
            'sender_device_id': source,
            'message_id': at == now.millisecondsSinceEpoch
                ? '55555555-5555-4555-8555-555555555555'
                : id,
            'encrypted_payload': 'v1:opaque',
            'observed_at': at,
          });
        }
      }
      expect(
        await dao.applyScopedHistoryPolicy(
          user,
          main,
          LocalHistoryRetention.days30,
        ),
        0,
      );
      expect(await dao.clearScopedHistory(user, main), 0);
      expect(await dao.clearHistory(), 0);
      expect(await dao.historyRecordCount(), 0);
      expect(
        await dao.relayObservations(userId: user, deviceId: main, calls: true),
        hasLength(2),
      );
      expect(
        await dao.relayObservations(
          userId: user,
          deviceId: source,
          calls: false,
        ),
        hasLength(1),
      );
      expect(
        await dao.deleteRelayObservations(
          userId: user,
          deviceId: main,
          beforeOrAt: now.subtract(const Duration(days: 30)),
          beforeCommit: () async {},
        ),
        2,
      );
      expect(
        await dao.relayObservations(userId: user, deviceId: main, calls: true),
        hasLength(1),
      );
    },
  );
}
