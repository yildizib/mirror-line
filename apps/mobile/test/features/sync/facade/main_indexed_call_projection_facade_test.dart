import 'dart:convert';
import 'dart:async';
import 'dart:io';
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
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_indexed_call_projection_facade.dart';
import 'package:mirrorline/features/sync/facade/main_pending_call_reader_facade.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Test-only proxy pauses after the actual SQLite index query, without changing
// the underlying connection or transaction isolation.
class _PausedDatabase implements Database {
  _PausedDatabase(this.delegate, this.reached, this.resume);
  final Database delegate;
  final Completer<void> reached, resume;
  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) => delegate.transaction(
    (txn) => action(_PausedTransaction(txn, reached, resume)),
    exclusive: exclusive,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PausedTransaction implements Transaction {
  _PausedTransaction(this.delegate, this.reached, this.resume);
  final Transaction delegate;
  final Completer<void> reached, resume;
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    final result = await delegate.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    if (table == 'main_call_index') {
      reached.complete();
      await resume.future;
    }
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

  Future<void> addCheckpoint({
    int sequence = 1,
    String status = 'answered',
  }) async {
    final wrapper = StoredMainCallCheckpoint(
      scope: MainCallCheckpointScope(
        ownerUserId: user,
        ownerDeviceId: main,
        senderUserId: user,
        senderDeviceId: source,
        callToken: token,
        incomingMessageId: incomingId,
      ),
      lastSequence: sequence,
      revision: 1,
      callId: 'call',
      number: 'checkpoint',
      contactName: 'old',
      status: status,
    );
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
  test(
    'checkpoint state is extended by remaining contiguous pending',
    () async {
      await addIncoming();
      await addCheckpoint();
      expect((await read()).number, 'checkpoint');
      await addUpdate(2);
      await addUpdate(3, status: 'ended');
      final projected = await read();
      expect(
        (projected.number, projected.status, projected.contactName),
        ('new', 'ended', 'old'),
      );
    },
  );

  test(
    'checkpoint gap, overlap and late terminal contradiction fail closed',
    () async {
      await addIncoming();
      await addCheckpoint();
      await addUpdate(3, status: 'ended');
      await expectLater(read(), throwsFormatException);
      await db.delete('main_call_pending');
      await addUpdate(1);
      await expectLater(read(), throwsFormatException);
      await db.delete('main_call_pending');
      await db.delete('main_call_checkpoint');
      await addCheckpoint(status: 'missed');
      await addUpdate(2);
      await addUpdate(3, status: 'ended');
      await expectLater(read(), throwsFormatException);
    },
  );

  test(
    'checkpoint metadata, ciphertext and orphaned index fail closed',
    () async {
      await addIncoming();
      await addCheckpoint();
      await db.update('main_call_checkpoint', {'revision': 2});
      await expectLater(read(), throwsStateError);
      await db.update('main_call_checkpoint', {'revision': 1});
      final history = (await db.query('relay_call_observation')).single;
      await db.update('main_call_checkpoint', {
        'encrypted_payload': history['encrypted_payload'],
      });
      await expectLater(read(), throwsA(isA<Exception>()));
      await db.delete('main_call_index');
      await expectLater(read(), throwsStateError);
    },
  );

  test(
    'checkpoint appearing after captured snapshot waits for next read',
    () async {
      await addIncoming();
      var inserted = false;
      facade = MainIndexedCallProjectionFacade(
        dao: dao,
        pending: MainPendingCallReaderFacade(
          dao: dao,
          keyLoader: () async => key,
        ),
        keyLoader: () async => key,
        decrypt: (key, payload) async {
          if (!inserted) {
            inserted = true;
            await addCheckpoint();
          }
          return LocalStorageCrypto.decrypt(key, payload);
        },
      );
      expect((await read()).status, 'ringing');
      expect((await read()).status, 'answered');
    },
  );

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
  test('pending inserted after snapshot is deferred to next read', () async {
    await addIncoming();
    var inserted = false;
    facade = MainIndexedCallProjectionFacade(
      dao: dao,
      pending: MainPendingCallReaderFacade(
        dao: dao,
        keyLoader: () async => key,
      ),
      keyLoader: () async => key,
      decrypt: (key, payload) async {
        if (!inserted) {
          inserted = true;
          await addUpdate(1);
        }
        return LocalStorageCrypto.decrypt(key, payload);
      },
    );
    expect((await read()).status, 'ringing');
    expect((await read()).status, 'answered');
  });

  test(
    'pending deletion and incoming change after capture keep old snapshot',
    () async {
      await addIncoming();
      await addUpdate(1);
      var changed = false;
      facade = MainIndexedCallProjectionFacade(
        dao: dao,
        pending: MainPendingCallReaderFacade(
          dao: dao,
          keyLoader: () async => key,
        ),
        keyLoader: () async => key,
        decrypt: (key, payload) async {
          if (!changed) {
            changed = true;
            await db.delete('main_call_pending');
            await db.update('main_call_index', {'incoming_message_id': other});
          }
          return LocalStorageCrypto.decrypt(key, payload);
        },
      );
      expect((await read()).status, 'answered');
      await expectLater(read(), throwsStateError);
    },
  );

  test('writer racing index read cannot tear the SQLite snapshot', () async {
    final dir = await Directory.current.createTemp('snapshot_test_');
    final path = '${dir.path}/snapshot.sqlite';
    final first = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: AppDatabase.schemaVersion,
        onConfigure: (database) async {
          await database.rawQuery('PRAGMA journal_mode=WAL');
          await AppDatabase.instance.configureDatabase(database);
        },
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    final second = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(() async {
      await first.close();
      await second.close();
      await dir.delete(recursive: true);
    });
    final ciphertext = await LocalStorageCrypto.encrypt(key, 'test');
    await first.insert('relay_call_observation', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_user_id': user,
      'sender_device_id': source,
      'message_id': incomingId,
      'observed_at': 100,
      'encrypted_payload': ciphertext,
    });
    await first.insert('main_call_index', {
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_device_id': source,
      'call_token': token,
      'incoming_message_id': incomingId,
      'observed_at': 100,
    });
    final reached = Completer<void>();
    final resume = Completer<void>();
    final guarded = SyncPersistenceDao.forDatabase(
      _PausedDatabase(first, reached, resume),
    );
    final reading = guarded.readMainCallSnapshot(
      userId: user,
      mainDeviceId: main,
      sourceDeviceId: source,
      callToken: token,
    );
    await reached.future;
    final pendingRow = <String, Object?>{
      'owner_user_id': user,
      'owner_device_id': main,
      'sender_user_id': user,
      'sender_device_id': source,
      'call_token': token,
      'sequence': 1,
      'message_id': 'bbbbbbbb-bbbb-4bbb-8bbb-000000000001',
      'digest': Uint8List.fromList(List.filled(32, 1)),
      'deadline': 200,
      'created_at': 100,
      'encrypted_payload': ciphertext,
    };
    Future<bool> attemptWrite() async {
      try {
        await second.insert('main_call_pending', pendingRow);
        return true;
      } on DatabaseException catch (error) {
        if (!error.toString().toLowerCase().contains('locked')) rethrow;
        return false;
      }
    }

    final writing = attemptWrite();
    resume.complete();
    expect((await reading)!.pending, isEmpty);
    if (!await writing) await second.insert('main_call_pending', pendingRow);
    final fresh = await SyncPersistenceDao.forDatabase(first)
        .readMainCallSnapshot(
          userId: user,
          mainDeviceId: main,
          sourceDeviceId: source,
          callToken: token,
        );
    expect(fresh!.pending, hasLength(1));
  });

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
