import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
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
    dao = SyncPersistenceDao.forDatabase(db, clock: () => clock);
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
      Future<void> guard() async {
        checks++;
      }

      expect(
        await dao.completeRelayObservation(
          value,
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          beforeCommit: guard,
        ),
        ReplayDisposition.accepted,
      );
      expect(checks, 3);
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
          beforeCommit: guard,
        ),
        ReplayDisposition.idempotent,
      );
      expect(
        await dao.completeRelayObservation(
          row(type: type, digest: 2),
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          beforeCommit: guard,
        ),
        ReplayDisposition.conflict,
      );
    });
  }
  for (final failAt in [1, 2, 3]) {
    test('guard failure at $failAt rolls back and retains envelope', () async {
      final value = row();
      await dao.storeEnvelope(value);
      var checks = 0;
      await expectLater(
        dao.completeRelayObservation(
          value,
          encryptedPayload: 'v1:opaque',
          observedAt: 1,
          beforeCommit: () async {
            if (++checks == failAt) throw StateError('session changed');
          },
        ),
        throwsStateError,
      );
      expect(await db.query('relay_call_observation'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
      expect(await db.query('relay_envelope'), hasLength(1));
    });
  }
  test('rejects plaintext and conflicting target or expired inbox', () async {
    final value = row();
    await dao.storeEnvelope(value);
    await expectLater(
      dao.completeRelayObservation(
        value,
        encryptedPayload: 'plaintext',
        observedAt: 1,
        beforeCommit: () async {},
      ),
      throwsArgumentError,
    );
    await expectLater(
      dao.completeRelayObservation(
        value,
        encryptedPayload: 'v1:opaque',
        observedAt: 8640000000000001,
        beforeCommit: () async {},
      ),
      throwsArgumentError,
    );
    await expectLater(
      dao.completeRelayObservation(
        row(recipient: source),
        encryptedPayload: 'v1:opaque',
        observedAt: 1,
        beforeCommit: () async {},
      ),
      throwsArgumentError,
    );
    clock = now.add(const Duration(days: 7));
    expect(
      await dao.completeRelayObservation(
        value,
        encryptedPayload: 'v1:opaque',
        observedAt: 1,
        beforeCommit: () async {},
      ),
      ReplayDisposition.conflict,
    );
    expect(await db.query('relay_call_observation'), isEmpty);
  });
}
