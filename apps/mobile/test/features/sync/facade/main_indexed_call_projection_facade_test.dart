import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_update.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_indexed_call_projection_facade.dart';
import 'package:mirrorline/features/sync/facade/main_pending_call_reader_facade.dart';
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
  late MainIndexedCallProjectionFacade facade;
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
    facade = MainIndexedCallProjectionFacade(
      dao: dao,
      pending: MainPendingCallReaderFacade(
        dao: dao,
        keyLoader: () async => key,
      ),
      keyLoader: () async => key,
    );
  });
  tearDown(() => db.close());
  Future<void> addIncoming({String payloadCall = 'call'}) async {
    final event = RelayCallObservation(
      callId: payloadCall,
      number: 'old',
      contactName: 'old',
      observedAt: 100,
      notAfter: 200,
    );
    final wrapper = StoredRelayObservation(
      ownerUserId: user,
      ownerDeviceId: main,
      senderUserId: user,
      senderDeviceId: source,
      messageId: incomingId,
      observedAt: 100,
      messageType: RelayCallObservation.messageType,
      payload: utf8.decode(event.encode()),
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
        wrapper.encode(),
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
  }

  Future<void> addUpdate(int seq, {String status = 'answered'}) async {
    final id = 'bbbbbbbb-bbbb-4bbb-8bbb-${seq.toString().padLeft(12, '0')}';
    final isStatus = seq != 2;
    final payload = isStatus
        ? utf8.decode(
            RelayCallStatus(
              callId: 'call',
              sequence: seq,
              status: status,
              observedAt: 100,
              notAfter: 200,
            ).encode(),
          )
        : utf8.decode(
            RelayCallInfo(
              callId: 'call',
              sequence: seq,
              number: 'new',
              contactName: null,
              observedAt: 100,
              notAfter: 200,
            ).encode(),
          );
    final digest = Uint8List.fromList(List.filled(32, 1));
    final wrapper = StoredMainCallUpdate(
      ownerUserId: user,
      ownerDeviceId: main,
      senderUserId: user,
      senderDeviceId: source,
      messageId: id,
      messageType: isStatus
          ? RelayCallStatus.messageType
          : RelayCallInfo.messageType,
      callToken: token,
      digest: digest,
      createdAt: 100,
      sequence: seq,
      observedAt: 100,
      notAfter: 200,
      payload: payload,
    );
    await db.insert('main_call_pending', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_user_id': user,
      'sender_device_id': source,
      'call_token': token,
      'sequence': seq,
      'message_id': id,
      'digest': digest,
      'deadline': 200,
      'created_at': 100,
      'encrypted_payload': await LocalStorageCrypto.encrypt(
        key,
        wrapper.encode(),
      ),
    });
  }

  Future<dynamic> read({
    String owner = user,
    String src = source,
    String call = 'call',
    bool Function()? current,
  }) => facade.read(
    userId: owner,
    mainDeviceId: main,
    sourceDeviceId: src,
    callId: call,
    sessionCurrent: current ?? () => true,
  );

  test('exact indexed call combines contiguous status and info', () async {
    expect(await read(), isNull);
    await addIncoming();
    await addUpdate(2);
    await addUpdate(1);
    final result = await read();
    expect(
      (result.callId, result.status, result.number, result.contactName),
      ('call', 'answered', 'new', 'old'),
    );
    expect(await read(owner: other), isNull);
    expect(await read(src: other), isNull);
    expect(await read(call: 'different'), isNull);
  });
  test('broken index link and changed ciphertext fail closed', () async {
    await addIncoming();
    await db.update('main_call_index', {'incoming_message_id': other});
    await expectLater(read(), throwsStateError);
    await db.update('main_call_index', {'incoming_message_id': incomingId});
    await db.update('relay_call_observation', {
      'encrypted_payload': await LocalStorageCrypto.encrypt(key, 'swapped'),
    });
    await expectLater(read(), throwsFormatException);
  });
  test('incoming call ID must derive index token', () async {
    await addIncoming(payloadCall: 'different');
    await expectLater(read(), throwsStateError);
  });
  test(
    'gap and contradictory transition do not project partial state',
    () async {
      await addIncoming();
      await addUpdate(2);
      await expectLater(read(), throwsFormatException);
      await addUpdate(1, status: 'missed');
      await addUpdate(3, status: 'ended');
      await expectLater(read(), throwsFormatException);
    },
  );
  test('late session loss after decrypt prevents return', () async {
    await addIncoming();
    var current = true;
    facade = MainIndexedCallProjectionFacade(
      dao: dao,
      pending: MainPendingCallReaderFacade(
        dao: dao,
        keyLoader: () async => key,
      ),
      keyLoader: () async => key,
      decrypt: (key, payload) async {
        final result = await LocalStorageCrypto.decrypt(key, payload);
        current = false;
        return result;
      },
    );
    await expectLater(read(current: () => current), throwsStateError);
  });
}
