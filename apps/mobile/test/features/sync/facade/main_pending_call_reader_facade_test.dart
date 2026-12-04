import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_update.dart';
import 'package:mirrorline/features/sync/facade/main_pending_call_reader_facade.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const user = '11111111-1111-4111-8111-111111111111';
  const main = '22222222-2222-4222-8222-222222222222';
  const source = '33333333-3333-4333-8333-333333333333';
  const other = '44444444-4444-4444-8444-444444444444';
  const call = 'private-call';
  final key = SecretKey(List.filled(32, 7));
  Uint8List bytes(int length, [int value = 7]) =>
      Uint8List.fromList(List.filled(length, value));
  late Database db;
  late SyncPersistenceDao dao;
  late Uint8List token;
  late MainPendingCallReaderFacade reader;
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
      callId: call,
    );
    reader = MainPendingCallReaderFacade(dao: dao, keyLoader: () async => key);
  });
  tearDown(() => db.close());
  Future<List<Object>> read({
    String owner = user,
    String src = source,
    String id = call,
    bool Function()? current,
  }) => reader.read(
    userId: owner,
    mainDeviceId: main,
    sourceDeviceId: src,
    callId: id,
    sessionCurrent: current ?? () => true,
  );
  Future<void> insert(int seq, {String payloadCall = call}) async {
    final id = 'aaaaaaaa-aaaa-4aaa-8aaa-${seq.toString().padLeft(12, '0')}';
    final payload = seq == 1
        ? utf8.decode(
            const RelayCallStatus(
              callId: call,
              sequence: 1,
              status: 'answered',
              observedAt: 100,
              notAfter: 200,
            ).encode(),
          )
        : utf8.decode(
            RelayCallInfo(
              callId: payloadCall,
              sequence: seq,
              number: '123',
              contactName: null,
              observedAt: 100,
              notAfter: 200,
            ).encode(),
          );
    final wrapped = StoredMainCallUpdate(
      ownerUserId: user,
      ownerDeviceId: main,
      senderUserId: user,
      senderDeviceId: source,
      messageId: id,
      messageType: seq == 1
          ? RelayCallStatus.messageType
          : RelayCallInfo.messageType,
      callToken: token,
      digest: bytes(32),
      createdAt: 100,
      sequence: seq,
      observedAt: 100,
      notAfter: 200,
      payload: payload,
    ).encode();
    await db.insert('main_call_pending', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_user_id': user,
      'sender_device_id': source,
      'call_token': token,
      'sequence': seq,
      'message_id': id,
      'digest': bytes(32),
      'encrypted_payload': await LocalStorageCrypto.encrypt(key, wrapped),
      'deadline': 200,
      'created_at': 100,
    });
  }

  test(
    'scoped reads return immutable sequence-ordered typed updates',
    () async {
      expect(await read(), isEmpty);
      await insert(2);
      await insert(1);
      final items = await read();
      expect(items, hasLength(2));
      expect(items[0], isA<RelayCallStatus>());
      expect(items[1], isA<RelayCallInfo>());
      expect(() => items.clear(), throwsUnsupportedError);
      expect(await read(owner: other), isEmpty);
      expect(await read(src: other), isEmpty);
      expect(await read(id: 'different'), isEmpty);
      expect(
        (await db.query('main_call_pending')).toString(),
        isNot(contains(call)),
      );
    },
  );
  test('swapped ciphertext or modified metadata rejects all rows', () async {
    await insert(1);
    await insert(2);
    final rows = await db.query('main_call_pending', orderBy: 'sequence');
    await db.update(
      'main_call_pending',
      {'encrypted_payload': rows[1]['encrypted_payload']},
      where: 'sequence = ?',
      whereArgs: [1],
    );
    await expectLater(read(), throwsStateError);
    await db.update(
      'main_call_pending',
      {
        'encrypted_payload': rows[0]['encrypted_payload'],
        'digest': bytes(32, 8),
      },
      where: 'sequence = ?',
      whereArgs: [1],
    );
    await expectLater(read(), throwsStateError);
    await db.update(
      'main_call_pending',
      {'digest': bytes(32), 'created_at': 101},
      where: 'sequence = ?',
      whereArgs: [1],
    );
    await expectLater(read(), throwsStateError);
    await db.update(
      'main_call_pending',
      {'created_at': 100, 'sequence': 3},
      where: 'sequence = ?',
      whereArgs: [1],
    );
    await expectLater(read(), throwsStateError);
  });
  test('snapshot token mismatch is rejected before decrypt', () async {
    await insert(1);
    final row = Map<String, Object?>.from(
      (await db.query('main_call_pending')).single,
    );
    row['call_token'] = bytes(32, 8);
    var decryptCalled = false;
    reader = MainPendingCallReaderFacade(
      dao: dao,
      keyLoader: () async => key,
      decrypt: (key, value) async {
        decryptCalled = true;
        return LocalStorageCrypto.decrypt(key, value);
      },
    );
    await expectLater(
      reader.decodeSnapshot(
        rows: [row],
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: call,
        sessionCurrent: () => true,
      ),
      throwsStateError,
    );
    expect(decryptCalled, isFalse);
  });

  test('payload call ID must derive the scoped token', () async {
    await insert(2, payloadCall: 'other-call');
    await expectLater(read(), throwsStateError);
  });
  test('rejects a corrupt snapshot exceeding the per-call bound', () async {
    for (var i = 1; i <= 65; i++) {
      await insert(i);
    }
    await expectLater(read(), throwsStateError);
  });

  test('missing key and late session loss fail closed', () async {
    reader = MainPendingCallReaderFacade(dao: dao, keyLoader: () async => null);
    await expectLater(read(), throwsStateError);
    await insert(1);
    var alive = true;
    reader = MainPendingCallReaderFacade(
      dao: dao,
      keyLoader: () async => key,
      decrypt: (key, value) async {
        final clear = await LocalStorageCrypto.decrypt(key, value);
        alive = false;
        return clear;
      },
    );
    await expectLater(read(current: () => alive), throwsStateError);
  });
}
