import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_update.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late DateTime now;
  late SyncPersistenceDao dao;
  const user = '11111111-1111-4111-8111-111111111111';
  const device = '22222222-2222-4222-8222-222222222222';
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
    now = DateTime.utc(2026, 1, 10);
    dao = SyncPersistenceDao.forDatabase(db, clock: () => now);
    await dao.saveServerIdentity(user, device);
  });
  tearDown(() => db.close());
  Uint8List bytes(int length, [int value = 1]) =>
      Uint8List.fromList(List.filled(length, value));
  RelayEnvelopeRecord envelope({
    required String messageId,
    int digest = 1,
    String messageType = 'event',
    int protocolVersion = 1,
    String? recipientUserId,
    DateTime? createdAt,
    DateTime? acceptedAt,
    DateTime? expiresAt,
  }) => RelayEnvelopeRecord(
    direction: 'outbox',
    messageId: messageId,
    protocolVersion: protocolVersion,
    messageType: messageType,
    senderUserId: user,
    senderDeviceId: device,
    recipientUserId: recipientUserId ?? user,
    recipientDeviceId: device,
    senderKeyVersion: 1,
    recipientKeyVersion: 1,
    nonce: bytes(12),
    ciphertext: bytes(16),
    signature: bytes(64),
    digest: bytes(32, digest),
    createdAt: createdAt ?? now,
    acceptedAt: acceptedAt,
    expiresAt: expiresAt,
  );

  test('encrypts bound Main update before fenced SQLite staging', () async {
    const source = '33333333-3333-4333-8333-333333333333';
    await dao.saveServerIdentity(user, source);
    for (final id in [device, source]) {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: id,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32),
        fingerprint: bytes(32),
        status: DeviceKeyStatus.active,
      );
    }
    final localKey = SecretKey(bytes(32, 9));
    final protectedDao = SyncPersistenceDao.forDatabase(
      db,
      clock: () => now,
      keyLoader: () async => localKey,
    );
    final timestamp = now.millisecondsSinceEpoch;
    RelayEnvelopeRecord makeRow(String id) => RelayEnvelopeRecord(
      direction: 'inbox',
      messageId: id,
      protocolVersion: 1,
      messageType: RelayCallStatus.messageType,
      senderUserId: user,
      senderDeviceId: source,
      recipientUserId: user,
      recipientDeviceId: device,
      senderKeyVersion: 1,
      recipientKeyVersion: 1,
      nonce: bytes(12),
      ciphertext: bytes(16),
      signature: bytes(64),
      digest: bytes(32),
      createdAt: now,
      acceptedAt: now,
      expiresAt: now.add(const Duration(days: 7)),
    );
    final row = makeRow('aaaaaaaa-aaaa-4aaa-8aaa-000000000091');
    final payload = utf8.decode(
      RelayCallStatus(
        callId: 'private-call-id',
        sequence: 1,
        status: 'ended',
        observedAt: timestamp,
        notAfter: timestamp + 60000,
      ).encode(),
    );
    final token = bytes(32, 7);
    await protectedDao.storeEnvelope(row);
    Future<ReplayDisposition> stage({
      String? body,
      int seq = 1,
      int? deadline,
      Future<void> Function()? check,
    }) => protectedDao.encryptAndStageMainCallUpdate(
      row,
      callToken: token,
      sequence: seq,
      validatedPayload: body ?? payload,
      observedAt: timestamp,
      deadline: deadline ?? timestamp + 60000,
      createdAt: timestamp,
      beforeCommit: check ?? () async {},
      admissionCurrent: () => true,
    );
    await expectLater(stage(seq: 2), throwsFormatException);
    await expectLater(stage(deadline: timestamp + 1), throwsFormatException);
    await expectLater(stage(body: '{}'), throwsFormatException);
    var checks = 0;
    await expectLater(
      stage(
        check: () async {
          if (++checks == 2) throw StateError('withdrawn');
        },
      ),
      throwsStateError,
    );
    expect(await db.query('main_call_pending'), isEmpty);
    expect(await db.query('replay_tombstone'), isEmpty);
    expect(await stage(), ReplayDisposition.accepted);
    final stored = (await db.query('main_call_pending')).single;
    expect(stored.toString(), isNot(contains('private-call-id')));
    final clear = await LocalStorageCrypto.decrypt(
      localKey,
      stored['encrypted_payload']! as String,
    );
    final wrapper = StoredMainCallUpdate.decode(clear!);
    expect(wrapper.payload, payload);
    bool matches({
      String id = 'aaaaaaaa-aaaa-4aaa-8aaa-000000000091',
      String type = RelayCallStatus.messageType,
      String owner = user,
      Uint8List? scope,
      int seq = 1,
      int? deadline,
    }) => wrapper.matches(
      ownerUserId: owner,
      ownerDeviceId: device,
      senderUserId: user,
      senderDeviceId: source,
      messageId: id,
      messageType: type,
      callToken: scope ?? token,
      digest: row.digest,
      createdAt: timestamp,
      sequence: seq,
      notAfter: deadline ?? timestamp + 60000,
    );
    expect(matches(), isTrue);
    expect(matches(id: 'swapped'), isFalse);
    expect(matches(type: RelayCallInfo.messageType), isFalse);
    expect(matches(owner: 'swapped'), isFalse);
    expect(matches(scope: bytes(32, 8)), isFalse);
    expect(matches(seq: 2), isFalse);
    expect(matches(deadline: timestamp + 1), isFalse);
    final altered = jsonDecode(clear) as Map<String, dynamic>;
    for (final change in <String, Object>{
      'sequence': 2,
      'messageType': RelayCallInfo.messageType,
      'ownerUserId': 'different',
      'ownerDeviceId': source,
      'observedAt': timestamp + 1,
      'notAfter': timestamp + 1,
      'callToken': base64Encode(bytes(31)),
    }.entries) {
      final changed = Map<String, dynamic>.from(altered)
        ..[change.key] = change.value;
      expect(
        () => StoredMainCallUpdate.decode(jsonEncode(changed)),
        throwsFormatException,
      );
    }
    final infoPayload = utf8.decode(
      RelayCallInfo(
        callId: 'private-call-id',
        sequence: 1,
        number: '123',
        contactName: null,
        observedAt: timestamp,
        notAfter: timestamp + 60000,
      ).encode(),
    );
    final infoWrapper = StoredMainCallUpdate(
      ownerUserId: user,
      ownerDeviceId: device,
      senderUserId: user,
      senderDeviceId: source,
      messageId: row.messageId,
      messageType: RelayCallInfo.messageType,
      callToken: token,
      digest: row.digest,
      createdAt: timestamp,
      sequence: 1,
      observedAt: timestamp,
      notAfter: timestamp + 60000,
      payload: infoPayload,
    );
    expect(
      StoredMainCallUpdate.decode(infoWrapper.encode()).payload,
      infoPayload,
    );
  });

  test(
    'indexed incoming atomically preserves history and scopes calls',
    () async {
      const source = '33333333-3333-4333-8333-333333333333';
      const otherSource = '66666666-6666-4666-8666-666666666666';
      final localDao = SyncPersistenceDao.forDatabase(
        db,
        clock: () => now,
        keyLoader: () async => SecretKey(bytes(32)),
      );
      for (final id in [device, source, otherSource]) {
        await localDao.saveServerIdentity(user, id);
        await localDao.addPublicKeyVersion(
          userId: user,
          deviceId: id,
          version: 1,
          signingPublicKey: bytes(32),
          encryptionPublicKey: bytes(32),
          fingerprint: bytes(32),
          status: DeviceKeyStatus.active,
        );
      }
      RelayEnvelopeRecord incoming(
        int id, {
        String sender = source,
        String owner = user,
      }) => RelayEnvelopeRecord(
        direction: 'inbox',
        messageId: 'aaaaaaaa-aaaa-4aaa-8aaa-${id.toString().padLeft(12, '0')}',
        protocolVersion: 1,
        messageType: RelayCallObservation.messageType,
        senderUserId: owner,
        senderDeviceId: sender,
        recipientUserId: owner,
        recipientDeviceId: device,
        senderKeyVersion: 1,
        recipientKeyVersion: 1,
        nonce: bytes(12),
        ciphertext: bytes(16),
        signature: bytes(64),
        digest: bytes(32, id),
        createdAt: now,
        acceptedAt: now,
        expiresAt: now.add(const Duration(days: 7)),
      );
      final observation = RelayCallObservation(
        callId: 'secret-call-id',
        number: 'private-number',
        contactName: 'private-name',
        observedAt: now.millisecondsSinceEpoch + 1000,
        notAfter: now.millisecondsSinceEpoch + 60000,
      );
      final payload = String.fromCharCodes(observation.encode());
      Future<ReplayDisposition> complete(
        RelayEnvelopeRecord row, {
        bool Function()? guard,
      }) => localDao.encryptAndCompleteIndexedCall(
        row,
        validatedPayload: payload,
        beforeCommit: () async {},
        admissionCurrent: guard ?? () => true,
      );
      final first = incoming(1);
      await localDao.storeEnvelope(first);
      expect(await complete(first), ReplayDisposition.accepted);
      expect(await complete(first), ReplayDisposition.idempotent);
      expect(
        (await db.query('main_call_index')).single.toString(),
        isNot(contains('secret-call-id')),
      );
      expect(
        (await db.query('relay_call_observation')).single.toString(),
        isNot(contains('private-number')),
      );
      final collision = incoming(2);
      await localDao.storeEnvelope(collision);
      expect(await complete(collision), ReplayDisposition.conflict);
      final other = incoming(3, sender: otherSource);
      await localDao.storeEnvelope(other);
      var calls = 0;
      await expectLater(
        complete(other, guard: () => ++calls < 3),
        throwsStateError,
      );
      expect(await db.query('main_call_index'), hasLength(1));
      expect(await db.query('relay_call_observation'), hasLength(1));
      expect(await db.query('replay_tombstone'), hasLength(1));
      expect(await complete(other), ReplayDisposition.accepted);
      expect(await db.query('main_call_index'), hasLength(2));
      expect(await db.query('relay_call_observation'), hasLength(2));
      expect(await db.query('relay_envelope'), hasLength(1));
      const otherOwner = '77777777-7777-4777-8777-777777777777';
      for (final id in [device, source]) {
        await localDao.saveServerIdentity(otherOwner, id);
        await localDao.addPublicKeyVersion(
          userId: otherOwner,
          deviceId: id,
          version: 1,
          signingPublicKey: bytes(32),
          encryptionPublicKey: bytes(32),
          fingerprint: bytes(32),
          status: DeviceKeyStatus.active,
        );
      }
      final independentOwner = incoming(4, owner: otherOwner);
      await localDao.storeEnvelope(independentOwner);
      expect(await complete(independentOwner), ReplayDisposition.accepted);
      expect(await db.query('main_call_index'), hasLength(3));
      expect(await db.query('relay_call_observation'), hasLength(3));
    },
  );

  test('v16 upgrade preserves pending and v17 index survives reopen', () async {
    final path =
        '${Directory.current.path}/.main-index-${DateTime.now().microsecondsSinceEpoch}.db';
    addTearDown(() => databaseFactoryFfi.deleteDatabase(path));
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 16,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    await old.insert('main_call_pending', {
      'owner_user_id': user,
      'owner_device_id': device,
      'sender_user_id': user,
      'sender_device_id': '33333333-3333-4333-8333-333333333333',
      'call_token': bytes(32),
      'sequence': 1,
      'message_id': 'pending',
      'digest': bytes(32),
      'encrypted_payload': 'encrypted',
      'deadline': 2,
      'created_at': 1,
    });
    await old.close();
    final upgraded = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 17,
        onUpgrade: AppDatabase.instance.upgradeTables,
      ),
    );
    expect(await upgraded.query('main_call_pending'), hasLength(1));
    await upgraded.insert('main_call_index', {
      'owner_user_id': user,
      'owner_device_id': device,
      'sender_device_id': '33333333-3333-4333-8333-333333333333',
      'call_token': bytes(32),
      'incoming_message_id': 'incoming',
      'observed_at': 1,
    });
    await upgraded.close();
    final reopened = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onUpgrade: AppDatabase.instance.upgradeTables,
      ),
    );
    expect(await reopened.query('main_call_pending'), hasLength(1));
    expect(await reopened.query('main_call_index'), hasLength(1));
    await AppDatabase.instance.resetDatabase(reopened);
    expect(await reopened.query('main_call_index'), isEmpty);
    await reopened.close();
  });

  test(
    'v17 upgrade adds v18 checkpoint tables without changing existing rows',
    () async {
      const source = '33333333-3333-4333-8333-333333333333';
      final path =
          '${Directory.current.path}/.checkpoint-${DateTime.now().microsecondsSinceEpoch}.db';
      addTearDown(() => databaseFactoryFfi.deleteDatabase(path));
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 17,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      await old.insert('main_call_index', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_device_id': source,
        'call_token': bytes(32),
        'incoming_message_id': 'incoming',
        'observed_at': 1,
      });
      await old.close();
      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onUpgrade: AppDatabase.instance.upgradeTables,
        ),
      );
      expect(await upgraded.query('main_call_index'), hasLength(1));
      expect(await upgraded.query('main_call_checkpoint'), isEmpty);
      expect(await upgraded.query('main_call_consumed_update'), isEmpty);
      final checkpoint = <String, Object?>{
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': bytes(32),
        'incoming_message_id': 'incoming',
        'last_sequence': 1,
        'revision': 1,
        'encrypted_payload': 'ciphertext',
      };
      final consumed = <String, Object?>{
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': bytes(32),
        'incoming_message_id': 'incoming',
        'sequence': 1,
        'message_id': 'message',
        'digest': bytes(32),
        'encrypted_proof': 'ciphertext',
      };
      await upgraded.insert('main_call_checkpoint', checkpoint);
      await upgraded.insert('main_call_consumed_update', consumed);
      await expectLater(
        upgraded.insert('main_call_consumed_update', consumed),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        upgraded.insert('main_call_checkpoint', {
          ...checkpoint,
          'revision': 0,
          'call_token': bytes(32, 9),
          'incoming_message_id': 'other',
        }),
        throwsA(isA<DatabaseException>()),
      );
      await AppDatabase.instance.resetDatabase(upgraded);
      expect(await upgraded.query('main_call_checkpoint'), isEmpty);
      expect(await upgraded.query('main_call_consumed_update'), isEmpty);
      await upgraded.close();
    },
  );

  test(
    'consumed proof replay is authenticated and fenced against replacement',
    () async {
      const source = '33333333-3333-4333-8333-333333333333';
      const id = 'aaaaaaaa-aaaa-4aaa-8aaa-000000000091';
      const incomingId = 'aaaaaaaa-aaaa-4aaa-8aaa-000000000092';
      final localKey = SecretKey(bytes(32, 9));
      final protectedDao = SyncPersistenceDao.forDatabase(
        db,
        clock: () => now,
        keyLoader: () async => localKey,
      );
      final token = await CallScopeToken.deriveMain(
        localKey: localKey,
        ownerUserId: user,
        mainDeviceId: device,
        sourceDeviceId: source,
        callId: 'call',
      );
      final at = now.millisecondsSinceEpoch;
      final digest = bytes(32, 7);
      final incoming = RelayCallObservation(
        callId: 'call',
        number: '',
        contactName: '',
        observedAt: at,
        notAfter: at + 60000,
      );
      final history = StoredRelayObservation(
        ownerUserId: user,
        ownerDeviceId: device,
        senderUserId: user,
        senderDeviceId: source,
        messageId: incomingId,
        observedAt: at,
        messageType: RelayCallObservation.messageType,
        payload: utf8.decode(incoming.encode()),
      );
      final scope = MainCallCheckpointScope(
        ownerUserId: user,
        ownerDeviceId: device,
        senderUserId: user,
        senderDeviceId: source,
        callToken: token,
        incomingMessageId: incomingId,
      );
      final checkpoint = StoredMainCallCheckpoint(
        scope: scope,
        lastSequence: 1,
        revision: 1,
        callId: 'call',
        number: '',
        contactName: '',
        status: 'ended',
      );
      final proof = StoredMainCallConsumedProof(
        scope: scope,
        sequence: 1,
        messageId: id,
        digest: digest,
      );
      final proofCipher = await LocalStorageCrypto.encrypt(
        localKey,
        proof.encode(),
      );
      await db.insert('main_call_index', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_device_id': source,
        'call_token': token,
        'incoming_message_id': incomingId,
        'observed_at': at,
      });
      await db.insert('relay_call_observation', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': incomingId,
        'observed_at': at,
        'encrypted_payload': await LocalStorageCrypto.encrypt(
          localKey,
          history.encode(),
        ),
      });
      await db.insert('main_call_checkpoint', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': token,
        'incoming_message_id': incomingId,
        'last_sequence': 1,
        'revision': 1,
        'encrypted_payload': await LocalStorageCrypto.encrypt(
          localKey,
          checkpoint.encode(),
        ),
      });
      await db.insert('main_call_consumed_update', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': token,
        'incoming_message_id': incomingId,
        'sequence': 1,
        'message_id': id,
        'digest': digest,
        'encrypted_proof': proofCipher,
      });
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': id,
        'digest': digest,
        'accepted_at': at,
        'dispatched_to_device_id': device,
      });
      final row = RelayEnvelopeRecord(
        direction: 'inbox',
        messageId: id,
        protocolVersion: 1,
        messageType: RelayCallStatus.messageType,
        senderUserId: user,
        senderDeviceId: source,
        recipientUserId: user,
        recipientDeviceId: device,
        senderKeyVersion: 1,
        recipientKeyVersion: 1,
        nonce: bytes(12),
        ciphertext: bytes(16),
        signature: bytes(64),
        digest: digest,
        createdAt: now,
        acceptedAt: now,
        expiresAt: now.add(const Duration(days: 7)),
      );
      Future<ReplayDisposition> stage({
        int sequence = 1,
        Uint8List? scopeToken,
        Future<void> Function()? check,
        bool Function()? current,
        SyncPersistenceDao? usingDao,
      }) => (usingDao ?? protectedDao).encryptAndStageMainCallUpdate(
        row,
        callToken: scopeToken ?? token,
        sequence: sequence,
        validatedPayload: utf8.decode(
          RelayCallStatus(
            callId: 'call',
            sequence: sequence,
            status: 'ended',
            observedAt: at,
            notAfter: at + 60000,
          ).encode(),
        ),
        observedAt: at,
        deadline: at + 60000,
        createdAt: at,
        beforeCommit: check ?? () async {},
        admissionCurrent: current ?? () => true,
      );
      expect(await stage(), ReplayDisposition.idempotent);
      final restartPath =
          '${Directory.current.path}/.consumed-restart-${DateTime.now().microsecondsSinceEpoch}.db';
      addTearDown(() => databaseFactoryFfi.deleteDatabase(restartPath));
      final file = await databaseFactoryFfi.openDatabase(
        restartPath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      for (final table in [
        'main_call_index',
        'relay_call_observation',
        'main_call_checkpoint',
        'main_call_consumed_update',
        'replay_tombstone',
      ]) {
        for (final saved in await db.query(table)) {
          await file.insert(table, saved);
        }
      }
      await file.close();
      final reopened = await databaseFactoryFfi.openDatabase(restartPath);
      addTearDown(reopened.close);
      final restartedDao = SyncPersistenceDao.forDatabase(
        reopened,
        clock: () => now,
        keyLoader: () async => localKey,
      );
      expect(await stage(usingDao: restartedDao), ReplayDisposition.idempotent);
      expect(await stage(sequence: 2), ReplayDisposition.conflict);
      expect(await stage(scopeToken: bytes(32, 8)), ReplayDisposition.conflict);
      final savedProof = (await db.query('main_call_consumed_update')).single;
      await db.delete('main_call_consumed_update');
      expect(await stage(), ReplayDisposition.conflict);
      await db.insert('main_call_consumed_update', savedProof);
      final savedCheckpoint = (await db.query('main_call_checkpoint')).single;
      await db.delete('main_call_checkpoint');
      expect(await stage(), ReplayDisposition.conflict);
      await db.insert('main_call_checkpoint', savedCheckpoint);
      final savedTombstone = (await db.query('replay_tombstone')).single;
      await db.delete('replay_tombstone');
      expect(await stage(), ReplayDisposition.conflict);
      await db.insert('replay_tombstone', savedTombstone);
      await db.insert('main_call_pending', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': token,
        'sequence': 1,
        'message_id': id,
        'digest': digest,
        'encrypted_payload': 'placeholder',
        'deadline': at + 60000,
        'created_at': at,
      });
      expect(await stage(), ReplayDisposition.conflict);
      await db.delete('main_call_pending');
      final wrongKeyDao = SyncPersistenceDao.forDatabase(
        db,
        clock: () => now,
        keyLoader: () async => SecretKey(bytes(32, 8)),
      );
      expect(
        await wrongKeyDao.encryptAndStageMainCallUpdate(
          row,
          callToken: token,
          sequence: 1,
          validatedPayload: utf8.decode(
            RelayCallStatus(
              callId: 'call',
              sequence: 1,
              status: 'ended',
              observedAt: at,
              notAfter: at + 60000,
            ).encode(),
          ),
          observedAt: at,
          deadline: at + 60000,
          createdAt: at,
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        ReplayDisposition.conflict,
      );
      await db.update('main_call_consumed_update', {'digest': bytes(32, 8)});
      expect(await stage(), ReplayDisposition.conflict);
      await db.update('main_call_consumed_update', {
        'digest': digest,
        'encrypted_proof': await LocalStorageCrypto.encrypt(
          localKey,
          'corrupt',
        ),
      });
      expect(await stage(), ReplayDisposition.conflict);
      await db.update('main_call_consumed_update', {
        'encrypted_proof': proofCipher,
      });
      var checks = 0;
      expect(
        await stage(
          check: () async {
            if (++checks == 3) {
              await db.update('main_call_consumed_update', {
                'encrypted_proof': await LocalStorageCrypto.encrypt(
                  localKey,
                  proof.encode(),
                ),
              });
            }
          },
        ),
        ReplayDisposition.conflict,
      );
      await expectLater(stage(current: () => false), throwsStateError);
      expect(await db.query('main_call_pending'), isEmpty);
      expect(await db.query('replay_tombstone'), hasLength(1));
    },
  );

  test('Main pending staging commits replay and fences rollback', () async {
    const source = '33333333-3333-4333-8333-333333333333';
    await dao.saveServerIdentity(user, source);
    for (final id in [device, source]) {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: id,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32),
        fingerprint: bytes(32),
        status: DeviceKeyStatus.active,
      );
    }
    RelayEnvelopeRecord row(
      int id, {
      String sender = source,
      String owner = user,
      String target = device,
    }) => RelayEnvelopeRecord(
      direction: 'inbox',
      messageId: 'aaaaaaaa-aaaa-4aaa-8aaa-${id.toString().padLeft(12, '0')}',
      protocolVersion: 1,
      messageType: 'mirrorline.call.status.v1',
      senderUserId: owner,
      senderDeviceId: sender,
      recipientUserId: owner,
      recipientDeviceId: target,
      senderKeyVersion: 1,
      recipientKeyVersion: 1,
      nonce: bytes(12),
      ciphertext: bytes(16),
      signature: bytes(64),
      digest: bytes(32, id),
      createdAt: now,
      acceptedAt: now,
      expiresAt: now.add(const Duration(days: 7)),
    );
    final encrypted = await LocalStorageCrypto.encrypt(
      SecretKey(bytes(32)),
      'private call id',
    );
    final timestamp = now.millisecondsSinceEpoch;
    Future<ReplayDisposition> stage(
      RelayEnvelopeRecord value,
      int sequence, {
      bool Function()? guard,
      Uint8List? token,
    }) => dao.stageMainCallUpdate(
      value,
      callToken: token ?? bytes(32, 7),
      sequence: sequence,
      encryptedPayload: encrypted,
      observedAt: timestamp,
      deadline: timestamp + 60000,
      createdAt: timestamp,
      admissionCurrent: guard ?? () => true,
    );
    final first = row(1);
    expect(await dao.storeEnvelope(first), ReplayDisposition.accepted);
    expect(await stage(first, 1), ReplayDisposition.accepted);
    expect(await stage(first, 1), ReplayDisposition.idempotent);
    expect(
      await stage(first, 1, token: bytes(32, 8)),
      ReplayDisposition.conflict,
    );
    final pending = await db.query('main_call_pending');
    expect(pending, hasLength(1));
    expect(pending.single.toString(), isNot(contains('private call id')));
    expect(await db.query('relay_envelope'), isEmpty);
    final second = row(2);
    await dao.storeEnvelope(second);
    const otherUser = '44444444-4444-4444-8444-444444444444';
    const otherDevice = '55555555-5555-4555-8555-555555555555';
    expect(
      await stage(row(2, owner: otherUser), 2),
      ReplayDisposition.conflict,
    );
    expect(
      await stage(row(2, sender: otherDevice), 2),
      ReplayDisposition.conflict,
    );
    expect(
      await stage(row(2, target: otherDevice), 2),
      ReplayDisposition.conflict,
    );
    await db.update(
      'relay_envelope',
      {'dispatch_claimed_at': timestamp},
      where: 'message_id = ?',
      whereArgs: [second.messageId],
    );
    expect(await stage(second, 2), ReplayDisposition.conflict);
    await db.update(
      'relay_envelope',
      {'dispatch_claimed_at': null},
      where: 'message_id = ?',
      whereArgs: [second.messageId],
    );
    now = now.add(const Duration(days: 8));
    expect(await stage(second, 2), ReplayDisposition.conflict);
    now = now.subtract(const Duration(days: 8));
    expect(await db.query('main_call_pending'), hasLength(1));
    expect(await db.query('replay_tombstone'), hasLength(1));
    expect(await db.query('relay_envelope'), hasLength(1));
    var checks = 0;
    await expectLater(
      stage(second, 2, guard: () => ++checks < 3),
      throwsStateError,
    );
    expect(await db.query('main_call_pending'), hasLength(1));
    expect(await db.query('relay_envelope'), hasLength(1));
    expect(await db.query('replay_tombstone'), hasLength(1));
    expect(await stage(second, 1), ReplayDisposition.conflict);
    expect(await stage(second, 2), ReplayDisposition.accepted);
    final third = row(3);
    await dao.storeEnvelope(third);
    for (var i = 3; i <= 64; i++) {
      await db.insert('main_call_pending', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': bytes(32, 7),
        'sequence': i,
        'message_id':
            'bbbbbbbb-bbbb-4bbb-8bbb-${i.toString().padLeft(12, '0')}',
        'digest': bytes(32),
        'encrypted_payload': encrypted,
        'deadline': timestamp + 60000,
        'created_at': timestamp,
      });
    }
    expect(await stage(third, 65), ReplayDisposition.conflict);
    expect(await db.query('relay_envelope'), hasLength(1));
    expect(await db.query('main_call_pending'), hasLength(64));
    const secondSource = '66666666-6666-4666-8666-666666666666';
    await dao.saveServerIdentity(user, secondSource);
    await dao.addPublicKeyVersion(
      userId: user,
      deviceId: secondSource,
      version: 1,
      signingPublicKey: bytes(32),
      encryptionPublicKey: bytes(32),
      fingerprint: bytes(32),
      status: DeviceKeyStatus.active,
    );
    final independent = row(4, sender: secondSource);
    expect(await dao.storeEnvelope(independent), ReplayDisposition.accepted);
    expect(await stage(independent, 1), ReplayDisposition.accepted);
    expect(await db.query('main_call_pending'), hasLength(65));
    for (var i = 1; i <= 959; i++) {
      await db.insert('main_call_pending', {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': bytes(32, 8 + (i - 1) ~/ 64),
        'sequence': 1 + (i - 1) % 64,
        'message_id':
            'cccccccc-cccc-4ccc-8ccc-${i.toString().padLeft(12, '0')}',
        'digest': bytes(32),
        'encrypted_payload': encrypted,
        'deadline': timestamp + 60000,
        'created_at': timestamp,
      });
    }
    expect(
      await stage(third, 1, token: bytes(32, 30)),
      ReplayDisposition.conflict,
    );
    expect(await db.query('relay_envelope'), hasLength(1));
  });

  test('v15 upgrade and reopen preserve existing and pending rows', () async {
    final path =
        '${Directory.current.path}/.main-pending-${DateTime.now().microsecondsSinceEpoch}.db';
    addTearDown(() => databaseFactoryFfi.deleteDatabase(path));
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 15,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    await old.insert('peer', {
      'id': 'legacy',
      'role': 'source',
      'ip': '0',
      'port': 1,
      'key': 'legacy',
      'created_at': 1,
    });
    await old.close();
    final upgraded = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 16,
        onUpgrade: AppDatabase.instance.upgradeTables,
      ),
    );
    expect(await upgraded.query('peer'), hasLength(1));
    await upgraded.insert('main_call_pending', {
      'owner_user_id': user,
      'owner_device_id': device,
      'sender_user_id': user,
      'sender_device_id': '33333333-3333-4333-8333-333333333333',
      'call_token': bytes(32),
      'sequence': 1,
      'message_id': 'message',
      'digest': bytes(32),
      'encrypted_payload': 'encrypted',
      'deadline': 2,
      'created_at': 1,
    });
    await upgraded.close();
    final reopened = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onUpgrade: AppDatabase.instance.upgradeTables,
      ),
    );
    expect(await reopened.query('main_call_pending'), hasLength(1));
    expect(await reopened.query('peer'), hasLength(1));
    await AppDatabase.instance.resetDatabase(reopened);
    expect(await reopened.query('main_call_pending'), isEmpty);
    await reopened.close();
    await databaseFactoryFfi.deleteDatabase(path);
  });

  test(
    'call sequence admission is atomic and survives outbox cleanup',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32),
        fingerprint: bytes(32),
        status: DeviceKeyStatus.active,
      );
      const incoming = 'mirrorline.call.incoming.v1';
      const update = 'mirrorline.call.status.v1';
      final token = bytes(32, 7);
      RelayEnvelopeRecord row(int id, String type) => envelope(
        messageId: 'aaaaaaaa-aaaa-4aaa-8aaa-${id.toString().padLeft(12, '0')}',
        messageType: type,
      );
      Future<bool> admit(
        int id,
        int seq,
        String type, {
        bool Function()? current,
      }) => dao.admitCallEnvelope(
        envelope: row(id, type),
        callToken: token,
        sequence: seq,
        admissionCurrent: current ?? () => true,
      );
      expect(await admit(1, 0, incoming), isTrue);
      expect(await admit(2, 0, incoming), isFalse);
      final results = await Future.wait([
        admit(3, 1, update),
        admit(4, 1, update),
      ]);
      expect(results.where((x) => x), hasLength(1));
      var checks = 0;
      await expectLater(
        admit(5, 2, update, current: () => ++checks < 3),
        throwsStateError,
      );
      expect(await db.query('relay_envelope'), hasLength(2));
      expect(
        (await db.query('source_call_sequence')).single['last_sequence'],
        1,
      );
      await db.delete('relay_envelope');
      expect(await admit(6, 0, incoming), isFalse);
      expect(await admit(7, 2, update), isTrue);
      await expectLater(admit(8, 3, 'event'), throwsArgumentError);
    },
  );

  test(
    'call counter persists on reopen and upgrade preserves v14 data',
    () async {
      final path =
          '${Directory.current.path}/.mirrorline-counter-${DateTime.now().microsecondsSinceEpoch}.db';
      addTearDown(() => databaseFactoryFfi.deleteDatabase(path));
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 14,
          onConfigure: AppDatabase.instance.configureDatabase,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      await old.insert('peer', {
        'id': 'preserved',
        'role': 'source',
        'ip': '0',
        'port': 1,
        'key': 'key',
        'created_at': 1,
      });
      await old.close();
      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 15,
          onConfigure: AppDatabase.instance.configureDatabase,
          onUpgrade: AppDatabase.instance.upgradeTables,
        ),
      );
      expect(await upgraded.query('peer'), hasLength(1));
      final scoped = {
        'user_id': user,
        'source_device_id': device,
        'peer_device_id': device,
        'call_token': bytes(32, 7),
        'last_sequence': 2,
      };
      await upgraded.insert('source_call_sequence', scoped);
      await upgraded.close();
      final reopened = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onUpgrade: AppDatabase.instance.upgradeTables,
        ),
      );
      expect(
        (await reopened.query('source_call_sequence')).single['last_sequence'],
        2,
      );
      await AppDatabase.instance.resetDatabase(reopened);
      expect(await reopened.query('source_call_sequence'), isEmpty);
      await reopened.close();
      await databaseFactoryFfi.deleteDatabase(path);
    },
  );

  test(
    'call scope isolates owner, source, peer and handles overflow',
    () async {
      final token = bytes(32, 9);
      const other = '33333333-3333-4333-8333-333333333333';
      for (final scope in [
        [user, device, device],
        [other, device, device],
        [user, other, device],
        [user, device, other],
      ]) {
        await db.insert('source_call_sequence', {
          'user_id': scope[0],
          'source_device_id': scope[1],
          'peer_device_id': scope[2],
          'call_token': token,
          'last_sequence': 0,
        });
      }
      expect(await db.query('source_call_sequence'), hasLength(4));
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32),
        fingerprint: bytes(32),
        status: DeviceKeyStatus.active,
      );
      await db.update(
        'source_call_sequence',
        {'last_sequence': 2147483647},
        where: 'user_id = ? AND source_device_id = ? AND peer_device_id = ?',
        whereArgs: [user, device, device],
      );
      expect(
        await dao.admitCallEnvelope(
          envelope: envelope(
            messageId: 'aaaaaaaa-aaaa-4aaa-8aaa-000000000010',
            messageType: 'mirrorline.call.status.v1',
          ),
          callToken: token,
          sequence: 2147483647,
          admissionCurrent: () => true,
        ),
        isFalse,
      );
      expect(await db.query('relay_envelope'), isEmpty);
    },
  );

  test(
    'fresh schema has default history policy and server identity isolation',
    () async {
      expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
      await expectLater(
        dao.updateMailboxCursor(user, 'bad', 'a', 1),
        throwsArgumentError,
      );
    },
  );
  test(
    'upgrade from version seven adds persistence tables idempotently',
    () async {
      await db.insert('peer', {
        'id': 'legacy-peer',
        'role': 'source',
        'ip': '0.0.0.0',
        'port': 1,
        'key': 'legacy',
        'created_at': 1,
      });
      await db.execute('DROP TABLE local_history_policy');
      await AppDatabase.instance.upgradeTables(db, 7, 8);
      await AppDatabase.instance.upgradeTables(db, 7, 8);
      expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
      expect(
        (await db.query(
          'peer',
          where: 'id = ?',
          whereArgs: ['legacy-peer'],
        )).single['key'],
        'legacy',
      );
    },
  );
  test('key versions are monotonic and replace active key', () async {
    await dao.addPublicKeyVersion(
      userId: user,
      deviceId: device,
      version: 1,
      signingPublicKey: bytes(32),
      encryptionPublicKey: bytes(32, 2),
      fingerprint: bytes(32, 3),
      status: DeviceKeyStatus.active,
    );
    await dao.addPublicKeyVersion(
      userId: user,
      deviceId: device,
      version: 2,
      signingPublicKey: bytes(32, 4),
      encryptionPublicKey: bytes(32, 5),
      fingerprint: bytes(32, 6),
      status: DeviceKeyStatus.active,
    );
    expect(
      (await db.query(
        'device_key_version',
        where: "status = 'active'",
      )).single['version'],
      2,
    );
    await expectLater(
      dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 2,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32),
        fingerprint: bytes(32),
        status: DeviceKeyStatus.pending,
      ),
      throwsStateError,
    );
  });
  test(
    'cursor and replay enforce monotonic and idempotent boundaries',
    () async {
      await dao.updateMailboxCursor(user, device, 'opaque-b', 1);
      await dao.updateMailboxCursor(user, device, 'opaque-b', 1);
      await expectLater(
        dao.updateMailboxCursor(user, device, 'opaque-other', 1),
        throwsStateError,
      );
      await expectLater(
        dao.updateMailboxCursor(user, device, 'opaque-a', 0),
        throwsStateError,
      );
      await expectLater(
        dao.updateMailboxCursor(
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          device,
          'opaque-c',
          2,
        ),
        throwsA(isA<DatabaseException>()),
      );
      await dao.updateMailboxCursor(user, device, 'opaque-c', 2);
      expect(
        await dao.recordReplay(
          user,
          device,
          '55555555-5555-4555-8555-555555555555',
          bytes(32),
        ),
        ReplayDisposition.accepted,
      );
      expect(
        await dao.recordReplay(
          user,
          device,
          '55555555-5555-4555-8555-555555555555',
          bytes(32),
        ),
        ReplayDisposition.idempotent,
      );
      expect(
        await dao.recordReplay(
          user,
          device,
          '55555555-5555-4555-8555-555555555555',
          bytes(32, 2),
        ),
        ReplayDisposition.conflict,
      );
      now = now.add(const Duration(days: 8));
      expect(await dao.cleanupReplay(), 1);
      now = now.add(const Duration(milliseconds: 1));
      expect(await dao.cleanupReplay(), 0);
    },
  );
  test(
    'synchronous admission withdrawal after insert rolls back outbox',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
      for (final failAt in [1, 2, 3]) {
        var checks = 0;
        await expectLater(
          dao.storeEnvelope(
            envelope(messageId: '33333333-3333-4333-8333-333333333333'),
            admissionCurrent: () => ++checks < failAt,
          ),
          throwsStateError,
        );
        expect(checks, failAt);
        expect(await db.query('relay_envelope'), isEmpty);
        expect(await db.query('replay_tombstone'), isEmpty);
      }
    },
  );
  test(
    'orphan cleanup uses local admission time and preserves replay scope',
    () async {
      const otherUser = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      const otherDevice = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      for (final (owner, target) in [
        (user, device),
        (otherUser, otherDevice),
      ]) {
        await dao.saveServerIdentity(owner, target);
        await dao.addPublicKeyVersion(
          userId: owner,
          deviceId: target,
          version: 1,
          signingPublicKey: bytes(32),
          encryptionPublicKey: bytes(32, 2),
          fingerprint: bytes(32, 3),
          status: DeviceKeyStatus.active,
        );
      }
      final start = now;
      Future<void> seed(
        int index,
        String type,
        Duration age, {
        String owner = user,
        String target = device,
        String direction = 'outbox',
      }) async {
        now = start.subtract(age);
        final message =
            '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}';
        await dao.storeEnvelope(
          RelayEnvelopeRecord(
            direction: direction,
            messageId: message,
            protocolVersion: 1,
            messageType: type,
            senderUserId: owner,
            senderDeviceId: target,
            recipientUserId: owner,
            recipientDeviceId: target,
            senderKeyVersion: 1,
            recipientKeyVersion: 1,
            nonce: bytes(12),
            ciphertext: bytes(16),
            signature: bytes(64),
            digest: bytes(32, index),
            createdAt: start.add(const Duration(days: 10)),
          ),
        );
      }

      await seed(1, 'mirrorline.call.incoming.v1', const Duration(minutes: 10));
      await seed(
        2,
        'mirrorline.call.incoming.v1',
        const Duration(minutes: 10) - const Duration(milliseconds: 1),
      );
      await seed(3, 'mirrorline.sms.incoming.v1', const Duration(hours: 24));
      await seed(
        4,
        'mirrorline.sms.incoming.v1',
        const Duration(hours: 24) - const Duration(milliseconds: 1),
      );
      await seed(
        5,
        'mirrorline.call.incoming.v1',
        const Duration(days: 20),
        owner: otherUser,
        target: otherDevice,
      );
      await seed(6, 'mirrorline.notification.v1', const Duration(days: 20));
      await seed(7, 'mirrorline.test.v1', const Duration(days: 20));
      await seed(8, 'unknown.v1', const Duration(days: 20));
      await seed(
        9,
        'mirrorline.call.incoming.v1',
        const Duration(days: 20),
        direction: 'inbox',
      );
      await seed(
        10,
        'mirrorline.call.incoming.v1',
        const Duration(seconds: -1),
      );
      for (final (index, type) in [
        (11, 'mirrorline.call.status.v1'),
        (14, 'mirrorline.call.info.v1'),
      ]) {
        await seed(index, type, const Duration(minutes: 10));
        await seed(
          index + 1,
          type,
          const Duration(minutes: 10) - const Duration(milliseconds: 1),
        );
        await seed(
          index + 2,
          type,
          const Duration(minutes: 10),
          owner: otherUser,
          target: otherDevice,
        );
      }
      now = start;
      expect(
        await dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        ),
        4,
      );
      final remainingIds = (await db.query(
        'relay_envelope',
      )).map((row) => row['message_id']).toSet();
      expect(remainingIds, {
        for (final index in [2, 4, 5, 6, 7, 8, 9, 10, 12, 13, 15, 16])
          '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}',
      });
      final tombstones = await db.query('replay_tombstone');
      expect(tombstones, hasLength(4));
      expect(tombstones.map((row) => row['message_id']).toSet(), {
        for (final index in [1, 3, 11, 14])
          '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}',
      });
      expect(
        tombstones.every(
          (row) => row['accepted_at'] == start.millisecondsSinceEpoch,
        ),
        isTrue,
      );
      expect(await dao.cleanupReplay(), 0);
      expect(
        await dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        ),
        0,
      );
      now = start.subtract(const Duration(days: 1));
      expect(
        await dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        ),
        0,
      );
      now = start.add(const Duration(days: 8));
      expect(await dao.cleanupReplay(), 4);
    },
  );

  test(
    'orphan cleanup guard failure rolls back tombstones and ciphertext',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
      final admission = now;
      final record = RelayEnvelopeRecord(
        direction: 'outbox',
        messageId: '33333333-3333-4333-8333-333333333333',
        protocolVersion: 1,
        messageType: 'mirrorline.call.incoming.v1',
        senderUserId: user,
        senderDeviceId: device,
        recipientUserId: user,
        recipientDeviceId: device,
        senderKeyVersion: 1,
        recipientKeyVersion: 1,
        nonce: bytes(12),
        ciphertext: bytes(16),
        signature: bytes(64),
        digest: bytes(32),
        createdAt: admission,
      );
      await dao.storeEnvelope(record);
      now = admission.add(const Duration(minutes: 10));
      var checks = 0;
      await expectLater(
        dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => ++checks < 4,
        ),
        throwsStateError,
      );
      expect(await db.query('relay_envelope'), hasLength(1));
      expect(await db.query('replay_tombstone'), isEmpty);
      final cleaning = dao.cleanupObservationOutbox(
        userId: user,
        deviceId: device,
        ownerCurrent: () => true,
      );
      final newRecord = RelayEnvelopeRecord(
        direction: 'outbox',
        messageId: '44444444-4444-4444-8444-444444444444',
        protocolVersion: 1,
        messageType: 'mirrorline.call.incoming.v1',
        senderUserId: user,
        senderDeviceId: device,
        recipientUserId: user,
        recipientDeviceId: device,
        senderKeyVersion: 1,
        recipientKeyVersion: 1,
        nonce: bytes(12),
        ciphertext: bytes(16),
        signature: bytes(64),
        digest: bytes(32, 2),
        createdAt: now,
      );
      final adding = dao.storeEnvelope(newRecord);
      expect(await cleaning, 1);
      expect(await adding, ReplayDisposition.accepted);
      expect(
        (await db.query('relay_envelope')).single['message_id'],
        newRecord.messageId,
      );
    },
  );

  test(
    'orphan cleanup bounds each batch and eventually reaches all rows',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
      final admission = now;
      for (var i = 1; i <= 101; i++) {
        final id = '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}';
        await dao.storeEnvelope(
          RelayEnvelopeRecord(
            direction: 'outbox',
            messageId: id,
            protocolVersion: 1,
            messageType: 'mirrorline.call.incoming.v1',
            senderUserId: user,
            senderDeviceId: device,
            recipientUserId: user,
            recipientDeviceId: device,
            senderKeyVersion: 1,
            recipientKeyVersion: 1,
            nonce: bytes(12),
            ciphertext: bytes(16),
            signature: bytes(64),
            digest: bytes(32),
            createdAt: admission,
          ),
        );
      }
      now = admission.add(const Duration(minutes: 10));
      expect(
        await dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        ),
        100,
      );
      expect(
        await dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        ),
        1,
      );
      expect(
        await dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        ),
        0,
      );
      expect(await db.query('replay_tombstone'), hasLength(101));
    },
  );

  for (final conflicting in [false, true]) {
    test(
      'orphan cleanup ${conflicting ? 'rolls back on conflicting' : 'preserves matching'} tombstone',
      () async {
        await dao.addPublicKeyVersion(
          userId: user,
          deviceId: device,
          version: 1,
          signingPublicKey: bytes(32),
          encryptionPublicKey: bytes(32, 2),
          fingerprint: bytes(32, 3),
          status: DeviceKeyStatus.active,
        );
        final admittedAt = now;
        const firstId = '33333333-3333-4333-8333-333333333333';
        const secondId = '44444444-4444-4444-8444-444444444444';
        for (final id in [firstId, secondId]) {
          await dao.storeEnvelope(
            RelayEnvelopeRecord(
              direction: 'outbox',
              messageId: id,
              protocolVersion: 1,
              messageType: 'mirrorline.call.incoming.v1',
              senderUserId: user,
              senderDeviceId: device,
              recipientUserId: user,
              recipientDeviceId: device,
              senderKeyVersion: 1,
              recipientKeyVersion: 1,
              nonce: bytes(12),
              ciphertext: bytes(16),
              signature: bytes(64),
              digest: bytes(32),
              createdAt: admittedAt,
            ),
          );
        }
        final originalTimestamp = admittedAt
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch;
        await db.insert('replay_tombstone', {
          'sender_user_id': user,
          'sender_device_id': device,
          'message_id': secondId,
          'digest': bytes(32, conflicting ? 2 : 1),
          'accepted_at': originalTimestamp,
        });
        now = admittedAt.add(const Duration(minutes: 10));
        final cleanup = dao.cleanupObservationOutbox(
          userId: user,
          deviceId: device,
          ownerCurrent: () => true,
        );
        if (conflicting) {
          await expectLater(cleanup, throwsStateError);
          expect(await db.query('relay_envelope'), hasLength(2));
          expect(await db.query('replay_tombstone'), hasLength(1));
        } else {
          expect(await cleanup, 2);
          expect(await db.query('relay_envelope'), isEmpty);
          expect(await db.query('replay_tombstone'), hasLength(2));
        }
        final saved = await db.query(
          'replay_tombstone',
          where: 'message_id = ?',
          whereArgs: [secondId],
        );
        expect(saved.single['accepted_at'], originalTimestamp);
        expect(saved.single['digest'], bytes(32, conflicting ? 2 : 1));
      },
    );
  }

  test('stores ciphertext only and rejects malformed envelope', () async {
    await dao.addPublicKeyVersion(
      userId: user,
      deviceId: device,
      version: 1,
      signingPublicKey: bytes(32),
      encryptionPublicKey: bytes(32, 2),
      fingerprint: bytes(32, 3),
      status: DeviceKeyStatus.active,
    );
    final record = RelayEnvelopeRecord(
      direction: 'outbox',
      messageId: '33333333-3333-4333-8333-333333333333',
      protocolVersion: 1,
      messageType: 'event',
      senderUserId: user,
      senderDeviceId: device,
      recipientUserId: user,
      recipientDeviceId: device,
      senderKeyVersion: 1,
      recipientKeyVersion: 1,
      nonce: bytes(12),
      ciphertext: bytes(16),
      signature: bytes(64),
      digest: bytes(32),
      createdAt: now,
    );
    expect(await dao.storeEnvelope(record), ReplayDisposition.accepted);
    expect(await dao.storeEnvelope(record), ReplayDisposition.idempotent);
    expect((await db.query('relay_envelope')).single['ciphertext'], bytes(16));
    await expectLater(
      dao.storeEnvelope(
        RelayEnvelopeRecord(
          direction: 'inbox',
          messageId: '44444444-4444-4444-8444-444444444444',
          protocolVersion: 1,
          messageType: 'event',
          senderUserId: user,
          senderDeviceId: device,
          recipientUserId: user,
          recipientDeviceId: device,
          senderKeyVersion: 1,
          recipientKeyVersion: 1,
          nonce: bytes(1),
          ciphertext: bytes(16),
          signature: bytes(64),
          digest: bytes(32),
          createdAt: now,
        ),
      ),
      throwsArgumentError,
    );
    await expectLater(
      dao.storeEnvelope(
        RelayEnvelopeRecord(
          direction: 'outbox',
          messageId: '45454545-4545-4454-8454-454545454545',
          protocolVersion: 1,
          messageType: 'event',
          senderUserId: user,
          senderDeviceId: device,
          recipientUserId: user,
          recipientDeviceId: device,
          senderKeyVersion: 1,
          recipientKeyVersion: 2,
          nonce: bytes(12),
          ciphertext: bytes(16),
          signature: bytes(64),
          digest: bytes(32),
          createdAt: now,
        ),
      ),
      throwsA(isA<DatabaseException>()),
    );
  });
  test(
    'envelope protocol invariants are enforced by DAO and database',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
      await expectLater(
        dao.storeEnvelope(
          envelope(
            messageId: '46464646-4646-4464-8464-464646464646',
            protocolVersion: 2,
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        dao.storeEnvelope(
          envelope(
            messageId: '47474747-4747-4474-8474-474747474747',
            acceptedAt: now,
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        dao.storeEnvelope(
          envelope(
            messageId: '48484848-4848-4484-8484-484848484848',
            expiresAt: now.add(const Duration(days: 7)),
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        dao.storeEnvelope(
          envelope(
            messageId: '49494949-4949-4494-8494-494949494949',
            acceptedAt: now,
            expiresAt: now.add(const Duration(days: 6)),
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        dao.storeEnvelope(
          envelope(
            messageId: '50505050-5050-4050-8050-505050505050',
            recipientUserId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ),
        ),
        throwsArgumentError,
      );

      Map<String, Object?> row(String messageId) => {
        'direction': 'outbox',
        'message_id': messageId,
        'protocol_version': 1,
        'message_type': 'event',
        'sender_user_id': user,
        'sender_device_id': device,
        'recipient_user_id': user,
        'recipient_device_id': device,
        'sender_key_version': 1,
        'recipient_key_version': 1,
        'nonce': bytes(12),
        'ciphertext': bytes(16),
        'signature': bytes(64),
        'digest': bytes(32),
        'accepted_at': null,
        'expires_at': null,
        'replay_recorded_at': now.millisecondsSinceEpoch,
        'created_at': now.millisecondsSinceEpoch,
      };
      final badProtocol = row('51515151-5151-4151-8151-515151515151');
      badProtocol['protocol_version'] = 2;
      await expectLater(
        db.insert('relay_envelope', badProtocol),
        throwsA(isA<DatabaseException>()),
      );
      final unpairedTimes = row('52525252-5252-4252-8252-525252525252');
      unpairedTimes['accepted_at'] = now.millisecondsSinceEpoch;
      await expectLater(
        db.insert('relay_envelope', unpairedTimes),
        throwsA(isA<DatabaseException>()),
      );
    },
  );
  test('pending envelopes omit ciphertext after expiry', () async {
    await dao.addPublicKeyVersion(
      userId: user,
      deviceId: device,
      version: 1,
      signingPublicKey: bytes(32),
      encryptionPublicKey: bytes(32, 2),
      fingerprint: bytes(32, 3),
      status: DeviceKeyStatus.active,
    );
    await dao.storeEnvelope(
      envelope(
        messageId: '53535353-5353-4353-8353-535353535353',
        acceptedAt: now,
        expiresAt: now.add(const Duration(days: 7)),
      ),
    );
    expect((await dao.pendingEnvelopes('outbox')).single.messageType, 'event');
    now = now.add(const Duration(days: 7));
    expect(await dao.pendingEnvelopes('outbox'), isEmpty);
  });
  test(
    'envelope instants round-trip as UTC and expire at the same instant',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
      final created = DateTime.parse('2026-01-10T05:30:00+05:30');
      final accepted = DateTime.parse('2026-01-11T05:30:00+05:30');
      final expires = DateTime.parse('2026-01-18T05:30:00+05:30');
      now = accepted;
      await dao.storeEnvelope(
        envelope(
          messageId: '54545454-5454-4454-8454-545454545454',
          createdAt: created,
          acceptedAt: accepted,
          expiresAt: expires,
        ),
      );
      final stored = (await dao.pendingEnvelopes('outbox')).single;
      expect(stored.createdAt, created.toUtc());
      expect(stored.acceptedAt, accepted.toUtc());
      expect(stored.expiresAt, expires.toUtc());
      expect(stored.createdAt.isUtc, isTrue);
      expect(stored.acceptedAt!.isUtc, isTrue);
      expect(stored.expiresAt!.isUtc, isTrue);
      now = expires;
      expect(await dao.pendingEnvelopes('outbox'), isEmpty);
      expect(await dao.expireEnvelopes(), 1);
    },
  );
  test(
    'requires canonical lowercase UUIDv4 identities and message ids',
    () async {
      await expectLater(
        dao.saveServerIdentity('11111111-1111-1111-8111-111111111111', device),
        throwsArgumentError,
      );
      await expectLater(
        dao.saveServerIdentity('AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA', device),
        throwsArgumentError,
      );
      await expectLater(
        dao.recordReplay(
          user,
          device,
          '55555555-5555-4555-8555-55555555555A',
          bytes(32),
        ),
        throwsArgumentError,
      );
    },
  );
  test(
    'acknowledgement and expiry purge ciphertext but retain replay tombstones',
    () async {
      await dao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );
      const acknowledgedId = '78787878-7878-4787-8787-787878787878';
      final acknowledged = envelope(messageId: acknowledgedId);
      expect(await dao.storeEnvelope(acknowledged), ReplayDisposition.accepted);
      final acknowledgedAt = now;
      now = now.add(const Duration(days: 6));
      expect(
        await dao.acknowledgeEnvelope(user, device, acknowledgedId),
        isTrue,
      );
      expect(
        await dao.acknowledgeEnvelope(
          user,
          device,
          'abababab-abab-4aba-8aba-abababababab',
        ),
        isFalse,
      );
      expect(
        await dao.acknowledgeEnvelope(user, device, acknowledgedId),
        isTrue,
      );
      expect(await db.query('relay_envelope'), isEmpty);
      expect(
        await dao.storeEnvelope(acknowledged),
        ReplayDisposition.idempotent,
      );
      expect(
        await dao.storeEnvelope(envelope(messageId: acknowledgedId, digest: 2)),
        ReplayDisposition.conflict,
      );
      now = acknowledgedAt.add(const Duration(days: 8));
      expect(await dao.cleanupReplay(), 1);
      now = now.add(const Duration(milliseconds: 1));
      expect(await dao.cleanupReplay(), 0);

      const expiringId = '89898989-8989-4989-8989-898989898989';
      final expiringRecordedAt = now;
      final expiring = envelope(
        messageId: expiringId,
        acceptedAt: now,
        expiresAt: now.add(const Duration(days: 7)),
      );
      expect(await dao.storeEnvelope(expiring), ReplayDisposition.accepted);
      now = now.add(const Duration(days: 7));
      expect(await dao.expireEnvelopes(), 1);
      now = now.add(const Duration(milliseconds: 1));
      expect(await dao.expireEnvelopes(), 0);
      expect(await db.query('relay_envelope'), isEmpty);
      expect(await dao.acknowledgeEnvelope(user, device, expiringId), isTrue);
      expect(await dao.storeEnvelope(expiring), ReplayDisposition.idempotent);
      expect(
        await dao.storeEnvelope(
          envelope(
            messageId: expiringId,
            digest: 2,
            acceptedAt: expiring.acceptedAt,
            expiresAt: expiring.expiresAt,
          ),
        ),
        ReplayDisposition.conflict,
      );
      now = expiringRecordedAt.add(const Duration(days: 8));
      expect(await dao.cleanupReplay(), 1);
      now = now.add(const Duration(milliseconds: 1));
      expect(await dao.cleanupReplay(), 0);

      const conflictingId = '90909090-9090-4090-8090-909090909090';
      final conflicting = envelope(
        messageId: conflictingId,
        acceptedAt: now,
        expiresAt: now.add(const Duration(days: 7)),
      );
      expect(await dao.storeEnvelope(conflicting), ReplayDisposition.accepted);
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': device,
        'message_id': conflictingId,
        'digest': bytes(32, 2),
        'accepted_at': now.millisecondsSinceEpoch,
      });
      now = now.add(const Duration(days: 7));
      await expectLater(dao.expireEnvelopes(), throwsStateError);
      final retained = await db.query(
        'relay_envelope',
        where: 'message_id = ?',
        whereArgs: [conflictingId],
      );
      expect(retained.single['ciphertext'], bytes(16));
    },
  );
  test('history policies and cleanup keep replay records separate', () async {
    for (final policy in LocalHistoryRetention.values) {
      await dao.setHistoryPolicy(policy);
      expect(await dao.historyPolicy(), policy);
    }
    await dao.setHistoryPolicy(LocalHistoryRetention.days7);
    await dao.addEncryptedLocalHistory(
      'v1:opaque',
      occurredAt: now.subtract(const Duration(days: 7)),
    );
    await expectLater(
      dao.addEncryptedLocalHistory('plaintext'),
      throwsArgumentError,
    );
    await dao.recordReplay(
      user,
      device,
      '66666666-6666-4666-8666-666666666666',
      bytes(32),
    );
    expect(await dao.cleanupHistory(), 1);
    now = now.add(const Duration(milliseconds: 1));
    expect(await dao.cleanupHistory(), 0);
    expect((await db.query('replay_tombstone')).length, 1);
  });
  test(
    'concurrent replay admission is idempotent and rollback leaves no row',
    () async {
      final results = await Future.wait([
        dao.recordReplay(
          user,
          device,
          '77777777-7777-4777-8777-777777777777',
          bytes(32),
        ),
        dao.recordReplay(
          user,
          device,
          '77777777-7777-4777-8777-777777777777',
          bytes(32),
        ),
      ]);
      expect(
        results,
        containsAll(<ReplayDisposition>[
          ReplayDisposition.accepted,
          ReplayDisposition.idempotent,
        ]),
      );
      await expectLater(
        dao.addPublicKeyVersion(
          userId: user,
          deviceId: device,
          version: 1,
          signingPublicKey: bytes(1),
          encryptionPublicKey: bytes(32),
          fingerprint: bytes(32),
          status: DeviceKeyStatus.active,
        ),
        throwsArgumentError,
      );
      expect((await db.query('device_key_version')).isEmpty, isTrue);
    },
  );
  test('live envelopes are replay admission history', () async {
    await dao.addPublicKeyVersion(
      userId: user,
      deviceId: device,
      version: 1,
      signingPublicKey: bytes(32),
      encryptionPublicKey: bytes(32, 2),
      fingerprint: bytes(32, 3),
      status: DeviceKeyStatus.active,
    );
    const messageId = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
    expect(
      await dao.storeEnvelope(envelope(messageId: messageId)),
      ReplayDisposition.accepted,
    );
    expect(
      await dao.recordReplay(user, device, messageId, bytes(32)),
      ReplayDisposition.idempotent,
    );
    expect(
      await dao.recordReplay(user, device, messageId, bytes(32, 2)),
      ReplayDisposition.conflict,
    );
    expect(await db.query('replay_tombstone'), isEmpty);
  });
  test(
    'file-backed independent handles reconcile replay and envelope races',
    () async {
      final testDatabaseRoot = Directory('build/test-databases');
      await testDatabaseRoot.create(recursive: true);
      final directory = await testDatabaseRoot.createTemp('sync-race-');
      final path = '${directory.path}/sync.db';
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
          version: AppDatabase.schemaVersion,
          singleInstance: false,
          onConfigure: AppDatabase.instance.configureDatabase,
        ),
      );
      addTearDown(() async {
        await first.close();
        await second.close();
        await directory.delete(recursive: true);
      });
      final firstDao = SyncPersistenceDao.forDatabase(first, clock: () => now);
      final secondDao = SyncPersistenceDao.forDatabase(
        second,
        clock: () => now,
      );
      await firstDao.saveServerIdentity(user, device);
      await firstDao.addPublicKeyVersion(
        userId: user,
        deviceId: device,
        version: 1,
        signingPublicKey: bytes(32),
        encryptionPublicKey: bytes(32, 2),
        fingerprint: bytes(32, 3),
        status: DeviceKeyStatus.active,
      );

      const replaySameId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      final replaySame = await Future.wait([
        firstDao.recordReplay(user, device, replaySameId, bytes(32)),
        secondDao.recordReplay(user, device, replaySameId, bytes(32)),
      ]);
      expect(
        replaySame,
        containsAll([ReplayDisposition.accepted, ReplayDisposition.idempotent]),
      );
      const replayDifferentId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      final replayDifferent = await Future.wait([
        firstDao.recordReplay(user, device, replayDifferentId, bytes(32)),
        secondDao.recordReplay(user, device, replayDifferentId, bytes(32, 2)),
      ]);
      expect(
        replayDifferent,
        containsAll([ReplayDisposition.accepted, ReplayDisposition.conflict]),
      );

      RelayEnvelopeRecord raceEnvelope(String messageId, int digest) =>
          RelayEnvelopeRecord(
            direction: 'outbox',
            messageId: messageId,
            protocolVersion: 1,
            messageType: 'event',
            senderUserId: user,
            senderDeviceId: device,
            recipientUserId: user,
            recipientDeviceId: device,
            senderKeyVersion: 1,
            recipientKeyVersion: 1,
            nonce: bytes(12),
            ciphertext: bytes(16),
            signature: bytes(64),
            digest: bytes(32, digest),
            createdAt: now,
          );
      const envelopeSameId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
      final envelopeSame = await Future.wait([
        firstDao.storeEnvelope(raceEnvelope(envelopeSameId, 1)),
        secondDao.storeEnvelope(raceEnvelope(envelopeSameId, 1)),
      ]);
      expect(
        envelopeSame,
        containsAll([ReplayDisposition.accepted, ReplayDisposition.idempotent]),
      );
      const envelopeDifferentId = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
      final envelopeDifferent = await Future.wait([
        firstDao.storeEnvelope(raceEnvelope(envelopeDifferentId, 1)),
        secondDao.storeEnvelope(raceEnvelope(envelopeDifferentId, 2)),
      ]);
      expect(
        envelopeDifferent,
        containsAll([ReplayDisposition.accepted, ReplayDisposition.conflict]),
      );

      const envelopeReplaySameId = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
      final envelopeReplaySame = await Future.wait([
        firstDao.storeEnvelope(raceEnvelope(envelopeReplaySameId, 1)),
        secondDao.recordReplay(user, device, envelopeReplaySameId, bytes(32)),
      ]);
      expect(
        envelopeReplaySame,
        containsAll([ReplayDisposition.accepted, ReplayDisposition.idempotent]),
      );
      final sameEnvelopeRows = await first.query(
        'relay_envelope',
        where: 'message_id = ?',
        whereArgs: [envelopeReplaySameId],
      );
      final sameTombstoneRows = await first.query(
        'replay_tombstone',
        where: 'message_id = ?',
        whereArgs: [envelopeReplaySameId],
      );
      expect(sameEnvelopeRows.length + sameTombstoneRows.length, 1);

      const envelopeReplayDifferentId = 'ffffffff-ffff-4fff-8fff-ffffffffffff';
      final envelopeReplayDifferent = await Future.wait([
        firstDao.storeEnvelope(raceEnvelope(envelopeReplayDifferentId, 1)),
        secondDao.recordReplay(
          user,
          device,
          envelopeReplayDifferentId,
          bytes(32, 2),
        ),
      ]);
      expect(
        envelopeReplayDifferent,
        containsAll([ReplayDisposition.accepted, ReplayDisposition.conflict]),
      );
      final differentEnvelopeRows = await first.query(
        'relay_envelope',
        where: 'message_id = ?',
        whereArgs: [envelopeReplayDifferentId],
      );
      final differentTombstoneRows = await first.query(
        'replay_tombstone',
        where: 'message_id = ?',
        whereArgs: [envelopeReplayDifferentId],
      );
      expect(differentEnvelopeRows.length + differentTombstoneRows.length, 1);
    },
  );
  test('history is ciphertext-only and malformed values fail closed', () async {
    final key = SecretKey(List<int>.filled(32, 9));
    final secured = SyncPersistenceDao.forDatabase(
      db,
      keyLoader: () async => key,
      encrypt: LocalStorageCrypto.encrypt,
      decrypt: LocalStorageCrypto.decrypt,
    );
    await secured.addLocalHistory('private event');
    final stored =
        (await db.query('local_history_entry')).single['encrypted_payload']
            as String;
    expect(stored, startsWith(LocalStorageCrypto.currentPrefix));
    expect(stored, isNot(contains('private event')));
    expect(await secured.readLocalHistory(), ['private event']);
    await secured.addEncryptedLocalHistory(
      '${LocalStorageCrypto.currentPrefix}bad',
    );
    await expectLater(secured.readLocalHistory(), throwsStateError);
  });

  test('full reset restores the default history retention policy', () async {
    await dao.setHistoryPolicy(LocalHistoryRetention.days7);
    await dao.addEncryptedLocalHistory('v1:opaque');
    await db.insert('known_network', {
      'peer_id': 'synthetic-peer',
      'subnet_prefix': '192.0.2',
      'ip': '192.0.2.1',
      'port': 1,
      'last_seen_at': now.millisecondsSinceEpoch,
    });
    await AppDatabase.instance.resetDatabase(db);
    expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
    expect(await dao.encryptedLocalHistory(), isEmpty);
    expect(await db.query('known_network'), isEmpty);
  });

  test('full reset rolls back all data when one delete fails', () async {
    await dao.setHistoryPolicy(LocalHistoryRetention.days7);
    await db.insert('peer', {
      'id': 'reset-peer',
      'device_name': '',
      'role': 'source',
      'ip': '127.0.0.1',
      'port': 1,
      'key': 'key',
      'public_key': '',
      'created_at': now.millisecondsSinceEpoch,
    });
    await db.insert('call_event', {
      'id': 'reset-call',
      'direction': 'incoming',
      'number': '1',
      'contact_name': '',
      'timestamp': now.millisecondsSinceEpoch,
      'encrypted': '',
      'status': 'received',
      'created_at': now.millisecondsSinceEpoch,
    });
    final legacyNetwork = <String, Object>{
      'peer_id': 'reset-peer',
      'subnet_prefix': '192.0.2',
      'ip': '192.0.2.1',
      'port': 1,
      'last_seen_at': now.millisecondsSinceEpoch,
    };
    await db.insert('known_network', legacyNetwork);
    await db.insert('notification_event', {
      'id': 'synthetic-notification',
      'native_id': 'synthetic',
      'package_name': 'example.invalid',
      'encrypted': 'v1:opaque',
      'timestamp': now.millisecondsSinceEpoch,
      'created_at': now.millisecondsSinceEpoch,
    });
    await db.execute('''
      CREATE TRIGGER abort_notification_event_reset
      BEFORE DELETE ON notification_event
      BEGIN
        SELECT RAISE(ABORT, 'reset failure');
      END
    ''');

    await expectLater(
      AppDatabase.instance.resetDatabase(db),
      throwsA(isA<DatabaseException>()),
    );
    expect(await dao.historyPolicy(), LocalHistoryRetention.days7);
    expect(await db.query('peer'), hasLength(1));
    expect(await db.query('call_event'), hasLength(1));
    expect(await db.query('known_network'), [legacyNetwork]);
    expect(await db.query('notification_event'), hasLength(1));
  });
  test('device data reset atomically clears all owners relay state', () async {
    const otherUser = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const source = '33333333-3333-4333-8333-333333333333';
    final encrypted = await LocalStorageCrypto.encrypt(
      SecretKey(bytes(32)),
      'private',
    );
    final tracked = <String>[
      'relay_call_observation',
      'relay_sms_observation',
      'main_call_index',
      'main_call_pending',
      'main_call_checkpoint',
      'main_call_consumed_update',
      'source_call_sequence',
      'relay_envelope',
      'replay_tombstone',
      'observation_mailbox_cursor',
      'mailbox_cursor',
      'test_relay_cursor',
      'test_relay_status',
      'device_key_version',
      'server_identity',
    ];
    for (final (n, owner) in [user, otherUser].indexed) {
      await dao.saveServerIdentity(owner, device);
      await dao.saveServerIdentity(owner, source);
      for (final id in [device, source]) {
        await dao.addPublicKeyVersion(
          userId: owner,
          deviceId: id,
          version: 1,
          signingPublicKey: bytes(32),
          encryptionPublicKey: bytes(32),
          fingerprint: bytes(32),
          status: DeviceKeyStatus.active,
        );
      }
      final id =
          'aaaaaaaa-aaaa-4aaa-8aaa-${(n + 1).toString().padLeft(12, '0')}';
      final token = bytes(32, n + 1);
      for (final table in ['relay_call_observation', 'relay_sms_observation']) {
        await db.insert(table, {
          'owner_user_id': owner,
          'owner_device_id': device,
          'sender_user_id': owner,
          'sender_device_id': source,
          'message_id': id,
          'encrypted_payload': encrypted,
          'observed_at': 1,
        });
      }
      final scope = {
        'owner_user_id': owner,
        'owner_device_id': device,
        'sender_user_id': owner,
        'sender_device_id': source,
        'call_token': token,
      };
      await db.insert('main_call_index', {
        'owner_user_id': owner,
        'owner_device_id': device,
        'sender_device_id': source,
        'call_token': token,
        'incoming_message_id': id,
        'observed_at': 1,
      });
      await db.insert('main_call_pending', {
        ...scope,
        'sequence': 2,
        'message_id': '$id-pending',
        'digest': bytes(32),
        'encrypted_payload': encrypted,
        'deadline': 10,
        'created_at': 1,
      });
      await db.insert('main_call_checkpoint', {
        ...scope,
        'incoming_message_id': id,
        'last_sequence': 1,
        'revision': 1,
        'encrypted_payload': encrypted,
      });
      await db.insert('main_call_consumed_update', {
        ...scope,
        'incoming_message_id': id,
        'sequence': 1,
        'message_id': '$id-consumed',
        'digest': bytes(32),
        'encrypted_proof': encrypted,
      });
      await db.insert('source_call_sequence', {
        'user_id': owner,
        'source_device_id': source,
        'peer_device_id': device,
        'call_token': token,
        'last_sequence': 2,
      });
      await db.insert('replay_tombstone', {
        'sender_user_id': owner,
        'sender_device_id': source,
        'message_id': '$id-consumed',
        'digest': bytes(32),
        'accepted_at': 1,
        'dispatched_to_device_id': device,
      });
      await db.insert('relay_envelope', {
        'direction': 'inbox',
        'message_id': id,
        'protocol_version': 1,
        'message_type': 'mirrorline.sms.incoming.v1',
        'sender_user_id': owner,
        'sender_device_id': source,
        'recipient_user_id': owner,
        'recipient_device_id': device,
        'sender_key_version': 1,
        'recipient_key_version': 1,
        'nonce': bytes(12),
        'ciphertext': bytes(16),
        'signature': bytes(64),
        'digest': bytes(32),
        'replay_recorded_at': 1,
        'created_at': 1,
      });
      await db.insert('observation_mailbox_cursor', {
        'user_id': owner,
        'device_id': device,
        'cursor': 'cursor',
        'revision': 1,
      });
      await db.insert('mailbox_cursor', {
        'user_id': owner,
        'device_id': device,
        'cursor': 'cursor',
        'sequence': 1,
        'updated_at': 1,
      });
      await db.insert('test_relay_cursor', {
        'user_id': owner,
        'device_id': device,
        'peer_device_id': source,
        'cursor': 'cursor',
        'updated_at': 1,
      });
      await db.insert('test_relay_status', {
        'user_id': owner,
        'device_id': device,
        'peer_device_id': source,
        'sender_device_id': source,
        'message_id': id,
        'status': 'received',
        'updated_at': 1,
      });
      await db.insert('notification_event', {
        'id': 'notification-$n',
        'native_id': 'native',
        'package_name': 'test',
        'encrypted': encrypted,
        'timestamp': 1,
        'created_at': 1,
        'owner_user_id': owner,
        'owner_device_id': device,
      });
    }
    await dao.clearScopedHistory(user, device);
    for (final table in tracked) {
      expect(await db.query(table), isNotEmpty, reason: table);
    }
    expect(await db.query('notification_event'), hasLength(1));
    await db.execute(
      """CREATE TRIGGER fail_runtime_reset BEFORE DELETE ON main_call_pending
      BEGIN SELECT RAISE(ABORT, 'reset failure'); END""",
    );
    await expectLater(
      dao.resetAllDeviceData(),
      throwsA(isA<DatabaseException>()),
    );
    for (final table in tracked) {
      expect(await db.query(table), isNotEmpty, reason: table);
    }
    expect(await db.query('notification_event'), hasLength(1));
    await db.execute('DROP TRIGGER fail_runtime_reset');
    expect(await dao.resetAllDeviceData(), greaterThan(0));
    for (final table in tracked) {
      expect(await db.query(table), isEmpty, reason: table);
    }
    expect(await db.query('notification_event'), isEmpty);
    expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
    for (final table in ['relay_call_observation', 'relay_sms_observation']) {
      await db.insert(table, {
        'owner_user_id': user,
        'owner_device_id': device,
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': 'test-helper',
        'encrypted_payload': encrypted,
        'observed_at': 1,
      });
    }
    await AppDatabase.instance.resetDatabase(db);
    expect(await db.query('relay_call_observation'), isEmpty);
    expect(await db.query('relay_sms_observation'), isEmpty);
  });
}
