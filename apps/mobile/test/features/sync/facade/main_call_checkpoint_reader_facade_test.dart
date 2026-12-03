import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/main_call_update_fold.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_call_checkpoint_reader_facade.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const user = '11111111-1111-4111-8111-111111111111';
  const main = '22222222-2222-4222-8222-222222222222';
  const source = '33333333-3333-4333-8333-333333333333';
  const other = '44444444-4444-4444-8444-444444444444';
  const incomingId = 'aaaaaaaa-aaaa-4aaa-8aaa-000000000001';
  final key = SecretKey(List.filled(32, 7));
  late Database db;
  late SyncPersistenceDao dao;
  late Uint8List token;
  late MainCallCheckpointReaderFacade reader;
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
    dao = SyncPersistenceDao.forDatabase(db);
    token = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: user,
      mainDeviceId: main,
      sourceDeviceId: source,
      callId: 'call',
    );
    reader = MainCallCheckpointReaderFacade(
      dao: dao,
      keyLoader: () async => key,
    );
  });
  tearDown(() => db.close());
  Future<void> insert({
    int sequence = 2,
    String call = 'call',
    String number = 'new',
  }) async {
    const incoming = RelayCallObservation(
      callId: 'call',
      number: 'old',
      contactName: 'original',
      observedAt: 100,
      notAfter: 200,
    );
    final incomingWrapper = StoredRelayObservation(
      ownerUserId: user,
      ownerDeviceId: main,
      senderUserId: user,
      senderDeviceId: source,
      messageId: incomingId,
      observedAt: 100,
      messageType: RelayCallObservation.messageType,
      payload: utf8.decode(incoming.encode()),
    );
    final scope = MainCallCheckpointScope(
      ownerUserId: user,
      ownerDeviceId: main,
      senderUserId: user,
      senderDeviceId: source,
      callToken: token,
      incomingMessageId: incomingId,
    );
    final checkpoint = StoredMainCallCheckpoint(
      scope: scope,
      lastSequence: sequence,
      revision: 1,
      callId: call,
      number: number,
      contactName: 'original',
      status: sequence == 0 ? 'ringing' : 'answered',
    );
    await db.insert('relay_call_observation', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_user_id': user,
      'sender_device_id': source,
      'message_id': incomingId,
      'observed_at': 100,
      'encrypted_payload': await LocalStorageCrypto.encrypt(
        key,
        incomingWrapper.encode(),
      ),
    });
    await db.insert('main_call_index', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_device_id': source,
      'call_token': token,
      'incoming_message_id': incomingId,
      'observed_at': 100,
    });
    await db.insert('main_call_checkpoint', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_user_id': user,
      'sender_device_id': source,
      'call_token': token,
      'incoming_message_id': incomingId,
      'last_sequence': sequence,
      'revision': 1,
      'encrypted_payload': await LocalStorageCrypto.encrypt(
        key,
        checkpoint.encode(),
      ),
    });
  }

  Future<({MainCallFoldCheckpoint checkpoint, int revision})?> read({
    String owner = user,
    String src = source,
    String call = 'call',
    bool Function()? current,
  }) => reader.read(
    userId: owner,
    mainDeviceId: main,
    sourceDeviceId: src,
    callId: call,
    sessionCurrent: current ?? () => true,
  );

  test('missing checkpoint and foreign scopes return null', () async {
    expect(await read(), isNull);
    await insert();
    expect(await read(owner: other), isNull);
    expect(await read(src: other), isNull);
    expect(await read(call: 'other'), isNull);
  });
  test('restores validated state and continues contiguous fold', () async {
    await insert();
    final result = (await read())!;
    expect(
      (
        result.revision,
        result.checkpoint.lastSequence,
        result.checkpoint.state.number,
        result.checkpoint.state.status,
      ),
      (1, 2, 'new', 'answered'),
    );
    final next = advanceMainCallFold(result.checkpoint, [
      const RelayCallStatus(
        callId: 'call',
        sequence: 3,
        status: 'ended',
        observedAt: 100,
        notAfter: 200,
      ),
    ]);
    expect((next.lastSequence, next.state.status), (3, 'ended'));
  });
  test('broken index, swapped metadata and call scope fail closed', () async {
    await insert();
    await db.update('main_call_index', {'incoming_message_id': other});
    await expectLater(read(), throwsStateError);
    await db.delete('main_call_index');
    await expectLater(read(), throwsStateError);
  });
  test(
    'changed row revision and swapped incoming ciphertext fail closed',
    () async {
      await insert();
      await db.update('main_call_checkpoint', {'revision': 2});
      await expectLater(read(), throwsStateError);
      await db.update('main_call_checkpoint', {'revision': 1});
      final checkpoint = (await db.query('main_call_checkpoint')).single;
      await db.update('relay_call_observation', {
        'encrypted_payload': checkpoint['encrypted_payload'],
      });
      await expectLater(read(), throwsA(isA<Exception>()));
    },
  );
  test(
    'wrong ciphertext key and wrong checkpoint call ID fail closed',
    () async {
      await insert(call: 'different');
      await expectLater(read(), throwsStateError);
      final wrong = SecretKey(List.filled(32, 8));
      await db.update('main_call_checkpoint', {
        'encrypted_payload': await LocalStorageCrypto.encrypt(wrong, 'invalid'),
      });
      await expectLater(read(), throwsStateError);
    },
  );
  test('sequence zero must preserve the incoming materialization', () async {
    await insert(sequence: 0, number: 'different');
    await expectLater(read(), throwsFormatException);
  });
  test('missing key and stale caller fence return no state', () async {
    await insert();
    await expectLater(read(current: () => false), throwsStateError);
    reader = MainCallCheckpointReaderFacade(
      dao: dao,
      keyLoader: () async => null,
    );
    await expectLater(read(), throwsStateError);
  });
  test('caller session loss after decrypt rejects all results', () async {
    await insert();
    var current = true;
    reader = MainCallCheckpointReaderFacade(
      dao: dao,
      keyLoader: () async => key,
      decrypt: (key, value) async {
        final result = await LocalStorageCrypto.decrypt(key, value);
        current = false;
        return result;
      },
    );
    await expectLater(read(current: () => current), throwsStateError);
  });
}
