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
import 'package:mirrorline/features/sync/facade/main_call_compaction_facade.dart';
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

class _PostCommitDao extends SyncPersistenceDao {
  _PostCommitDao(super.db, this.afterCommit) : super.forDatabase();
  final void Function() afterCommit;
  @override
  Future<bool> compactMainCallPending({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required Uint8List callToken,
    required Map<String, Object?> expectedIndex,
    required Map<String, Object?> expectedHistory,
    required Map<String, Object?>? expectedCheckpoint,
    required List<({Map<String, Object?> pending, String encryptedProof})>
    selected,
    required String encryptedCheckpoint,
    required bool Function() admissionCurrent,
  }) async {
    final result = await super.compactMainCallPending(
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callToken: callToken,
      expectedIndex: expectedIndex,
      expectedHistory: expectedHistory,
      expectedCheckpoint: expectedCheckpoint,
      selected: selected,
      encryptedCheckpoint: encryptedCheckpoint,
      admissionCurrent: admissionCurrent,
    );
    if (result) afterCommit();
    return result;
  }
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

  test(
    'compaction is atomic and preserves projection and later pending',
    () async {
      await addIncoming();
      await addUpdate(1);
      await addUpdate(2);
      for (final row in await db.query('main_call_pending')) {
        await db.insert('replay_tombstone', {
          'sender_user_id': user,
          'sender_device_id': source,
          'message_id': row['message_id'],
          'digest': row['digest'],
          'accepted_at': 100,
          'dispatched_to_device_id': main,
        });
      }
      final initial = (await dao.readMainCallSnapshot(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callToken: token,
      ))!;
      // This higher sequence arrives after the captured compaction snapshot.
      await addUpdate(3, status: 'ended');
      final later = (await db.query(
        'main_call_pending',
        where: 'sequence = ?',
        whereArgs: [3],
      )).single;
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': later['message_id'],
        'digest': later['digest'],
        'accepted_at': 100,
        'dispatched_to_device_id': main,
      });
      final scope = MainCallCheckpointScope(
        ownerUserId: user,
        ownerDeviceId: main,
        senderUserId: user,
        senderDeviceId: source,
        callToken: token,
        incomingMessageId: incomingId,
      );
      Future<({Map<String, Object?> pending, String encryptedProof})> proof(
        Map<String, Object?> row,
      ) async {
        final wrapper = StoredMainCallConsumedProof(
          scope: scope,
          sequence: row['sequence']! as int,
          messageId: row['message_id']! as String,
          digest: row['digest']! as Uint8List,
        );
        return (
          pending: row,
          encryptedProof: await LocalStorageCrypto.encrypt(
            key,
            wrapper.encode(),
          ),
        );
      }

      Future<String> checkpoint(int sequence, int revision, String status) =>
          LocalStorageCrypto.encrypt(
            key,
            StoredMainCallCheckpoint(
              scope: scope,
              lastSequence: sequence,
              revision: revision,
              callId: 'call',
              number: 'new',
              contactName: 'old',
              status: status,
            ).encode(),
          );
      final selected = [
        await proof(initial.pending[0]),
        await proof(initial.pending[1]),
      ];
      final firstCipher = await checkpoint(2, 1, 'answered');
      Future<bool> commit({bool Function()? current}) =>
          dao.compactMainCallPending(
            userId: user,
            mainDeviceId: main,
            sourceDeviceId: source,
            callToken: token,
            expectedIndex: initial.index,
            expectedHistory: initial.history,
            expectedCheckpoint: initial.checkpoint,
            selected: selected,
            encryptedCheckpoint: firstCipher,
            admissionCurrent: current ?? () => true,
          );
      final before = await read();
      // Check 3 follows the first proof insert; 5 follows checkpoint insert;
      // 6 follows the first pending deletion. Each denial must roll back all.
      for (final failAt in [3, 5, 6]) {
        var checks = 0;
        await expectLater(
          commit(current: () => ++checks < failAt),
          throwsStateError,
        );
        expect(checks, failAt);
        expect(await db.query('main_call_checkpoint'), isEmpty);
        expect(await db.query('main_call_consumed_update'), isEmpty);
        expect(await db.query('main_call_pending'), hasLength(3));
        expect(await db.query('replay_tombstone'), hasLength(3));
      }
      final race = await Future.wait([commit(), commit()]);
      expect(race.where((result) => result), hasLength(1));
      expect(race.where((result) => !result), hasLength(1));
      expect(await db.query('main_call_consumed_update'), hasLength(2));
      expect(await db.query('main_call_pending'), hasLength(1));
      final after = await read();
      expect(
        (after.callId, after.number, after.contactName, after.status),
        (before.callId, before.number, before.contactName, before.status),
      );
      final advanced = (await dao.readMainCallSnapshot(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callToken: token,
      ))!;
      expect(
        await dao.compactMainCallPending(
          userId: user,
          mainDeviceId: main,
          sourceDeviceId: source,
          callToken: token,
          expectedIndex: advanced.index,
          expectedHistory: advanced.history,
          expectedCheckpoint: advanced.checkpoint,
          selected: [await proof(advanced.pending.single)],
          encryptedCheckpoint: await checkpoint(3, 2, 'ended'),
          admissionCurrent: () => true,
        ),
        isTrue,
      );
      expect(await db.query('main_call_pending'), isEmpty);
      expect(await db.query('main_call_consumed_update'), hasLength(3));
      final finalState = await read();
      expect(
        (finalState.number, finalState.status),
        (before.number, before.status),
      );
      expect((await db.query('main_call_checkpoint')).single['revision'], 2);
      final path =
          '${Directory.current.path}/.compact-reopen-${DateTime.now().microsecondsSinceEpoch}.db';
      addTearDown(() => databaseFactoryFfi.deleteDatabase(path));
      final file = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      for (final table in [
        'main_call_index',
        'relay_call_observation',
        'main_call_checkpoint',
        'main_call_pending',
        'main_call_consumed_update',
        'replay_tombstone',
      ]) {
        for (final saved in await db.query(table)) {
          await file.insert(table, saved);
        }
      }
      await file.close();
      final reopened = await databaseFactoryFfi.openDatabase(path);
      addTearDown(reopened.close);
      final reopenedDao = SyncPersistenceDao.forDatabase(reopened);
      final reopenedFacade = MainIndexedCallProjectionFacade(
        dao: reopenedDao,
        pending: MainPendingCallReaderFacade(
          dao: reopenedDao,
          keyLoader: () async => key,
        ),
        keyLoader: () async => key,
      );
      final restored = (await reopenedFacade.read(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
      ))!;
      expect(
        (restored.number, restored.status),
        (before.number, before.status),
      );
      expect(await reopened.query('main_call_consumed_update'), hasLength(3));
    },
  );

  test(
    'compaction rejects gaps, changed rows and missing tombstones',
    () async {
      await addIncoming();
      await addUpdate(1);
      await addUpdate(2);
      final snapshot = (await dao.readMainCallSnapshot(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callToken: token,
      ))!;
      final encrypted = await LocalStorageCrypto.encrypt(
        key,
        'already-validated-placeholder',
      );
      Future<bool> commit(List<Map<String, Object?>> rows) =>
          dao.compactMainCallPending(
            userId: user,
            mainDeviceId: main,
            sourceDeviceId: source,
            callToken: token,
            expectedIndex: snapshot.index,
            expectedHistory: snapshot.history,
            expectedCheckpoint: snapshot.checkpoint,
            selected: [
              for (final row in rows) (pending: row, encryptedProof: encrypted),
            ],
            encryptedCheckpoint: encrypted,
            admissionCurrent: () => true,
          );
      await expectLater(commit([snapshot.pending[1]]), throwsArgumentError);
      expect(await commit([snapshot.pending[0]]), isFalse);
      final row = snapshot.pending[0];
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': row['message_id'],
        'digest': row['digest'],
        'accepted_at': 100,
        'dispatched_to_device_id': main,
      });
      await db.update(
        'main_call_pending',
        {'deadline': 201},
        where: 'sequence = ?',
        whereArgs: [1],
      );
      expect(await commit([row]), isFalse);
      expect(await db.query('main_call_checkpoint'), isEmpty);
      expect(await db.query('main_call_consumed_update'), isEmpty);
      expect(await db.query('main_call_pending'), hasLength(2));
    },
  );

  test('compaction applies owner proof limit without eviction', () async {
    await addIncoming();
    await addUpdate(1);
    final snapshot = (await dao.readMainCallSnapshot(
      userId: user,
      mainDeviceId: main,
      sourceDeviceId: source,
      callToken: token,
    ))!;
    final row = snapshot.pending.single;
    await db.insert('replay_tombstone', {
      'sender_user_id': user,
      'sender_device_id': source,
      'message_id': row['message_id'],
      'digest': row['digest'],
      'accepted_at': 100,
      'dispatched_to_device_id': main,
    });
    final encrypted = await LocalStorageCrypto.encrypt(key, 'placeholder');
    final batch = db.batch();
    for (var i = 1; i <= 1024; i++) {
      batch.insert('main_call_consumed_update', {
        'owner_user_id': user,
        'owner_device_id': main,
        'sender_user_id': user,
        'sender_device_id': source,
        'call_token': Uint8List.fromList(List.filled(32, 8)),
        'incoming_message_id': incomingId,
        'sequence': i,
        'message_id':
            'cccccccc-cccc-4ccc-8ccc-${i.toString().padLeft(12, '0')}',
        'digest': Uint8List.fromList(List.filled(32, 1)),
        'encrypted_proof': encrypted,
      });
    }
    await batch.commit(noResult: true);
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
    );
    expect(
      await compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => true,
      ),
      MainCallCompactionResult.staleOrBackpressure,
    );
    expect(
      await dao.compactMainCallPending(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callToken: token,
        expectedIndex: snapshot.index,
        expectedHistory: snapshot.history,
        expectedCheckpoint: null,
        selected: [(pending: row, encryptedProof: encrypted)],
        encryptedCheckpoint: encrypted,
        admissionCurrent: () => true,
      ),
      isFalse,
    );
    expect(await db.query('main_call_consumed_update'), hasLength(1024));
    expect(await db.query('main_call_pending'), hasLength(1));
    expect(await db.query('main_call_checkpoint'), isEmpty);
  });

  test(
    'authenticated compaction validates and preserves projected state',
    () async {
      await addIncoming();
      await addUpdate(1);
      await addUpdate(2);
      for (final row in await db.query('main_call_pending')) {
        await db.insert('replay_tombstone', {
          'sender_user_id': user,
          'sender_device_id': source,
          'message_id': row['message_id'],
          'digest': row['digest'],
          'accepted_at': 100,
          'dispatched_to_device_id': main,
        });
      }
      final before = await read();
      var checks = 0;
      final compactor = MainCallCompactionFacade(
        dao: dao,
        keyLoader: () async => key,
      );
      Future<MainCallCompactionResult> compact() => compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async {
          checks++;
          return true;
        },
      );
      expect(await compact(), MainCallCompactionResult.compacted);
      expect(checks, greaterThan(5));
      final after = await read();
      expect(
        (after.number, after.contactName, after.status),
        (before.number, before.contactName, before.status),
      );
      expect(await db.query('main_call_pending'), isEmpty);
      expect(await db.query('main_call_consumed_update'), hasLength(2));
      expect(await compact(), MainCallCompactionResult.noUpdates);
      await addUpdate(3, status: 'ended');
      final third = (await db.query('main_call_pending')).single;
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': third['message_id'],
        'digest': third['digest'],
        'accepted_at': 100,
        'dispatched_to_device_id': main,
      });
      expect(await compact(), MainCallCompactionResult.compacted);
      expect((await db.query('main_call_checkpoint')).single['revision'], 2);
      expect((await read()).status, 'ended');
    },
  );

  test(
    'compaction rejects revoked policy, session, gap and bad ciphertext',
    () async {
      await addIncoming();
      await addUpdate(2);
      final compactor = MainCallCompactionFacade(
        dao: dao,
        keyLoader: () async => key,
      );
      Future<MainCallCompactionResult> compact({
        bool Function()? current,
        Future<bool> Function()? policy,
      }) => compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: current ?? () => true,
        authorize: policy ?? () async => true,
      );
      await expectLater(compact(policy: () async => false), throwsStateError);
      await expectLater(compact(current: () => false), throwsStateError);
      expect(await compact(), MainCallCompactionResult.blockedGap);
      await db.update('main_call_pending', {
        'encrypted_payload': await LocalStorageCrypto.encrypt(key, 'corrupt'),
      });
      await expectLater(compact(), throwsFormatException);
      expect(await db.query('main_call_checkpoint'), isEmpty);
      expect(await db.query('main_call_consumed_update'), isEmpty);
      expect(await db.query('main_call_pending'), hasLength(1));
    },
  );

  test('compaction rejects stale captured row and can retry', () async {
    await addIncoming();
    await addUpdate(1);
    final row = (await db.query('main_call_pending')).single;
    await db.insert('replay_tombstone', {
      'sender_user_id': user,
      'sender_device_id': source,
      'message_id': row['message_id'],
      'digest': row['digest'],
      'accepted_at': 100,
      'dispatched_to_device_id': main,
    });
    var changed = false;
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
      encrypt: (key, value) async {
        if (!changed) {
          changed = true;
          await db.update('main_call_pending', {'deadline': 201});
        }
        return LocalStorageCrypto.encrypt(key, value);
      },
    );
    Future<MainCallCompactionResult> compact() => compactor.compact(
      userId: user,
      mainDeviceId: main,
      sourceDeviceId: source,
      callId: 'call',
      sessionCurrent: () => true,
      authorize: () async => true,
    );
    expect(await compact(), MainCallCompactionResult.staleOrBackpressure);
    expect(await db.query('main_call_checkpoint'), isEmpty);
    await db.update('main_call_pending', {'deadline': 200});
    expect(await compact(), MainCallCompactionResult.compacted);
  });

  test(
    'policy withdrawal during encryption leaves all pending untouched',
    () async {
      await addIncoming();
      await addUpdate(1);
      var authorized = true;
      final compactor = MainCallCompactionFacade(
        dao: dao,
        keyLoader: () async => key,
        encrypt: (key, value) async {
          final cipher = await LocalStorageCrypto.encrypt(key, value);
          authorized = false;
          return cipher;
        },
      );
      await expectLater(
        compactor.compact(
          userId: user,
          mainDeviceId: main,
          sourceDeviceId: source,
          callId: 'call',
          sessionCurrent: () => true,
          authorize: () async => authorized,
        ),
        throwsStateError,
      );
      expect(await db.query('main_call_checkpoint'), isEmpty);
      expect(await db.query('main_call_consumed_update'), isEmpty);
      expect(await db.query('main_call_pending'), hasLength(1));
    },
  );

  test('late session loss during decrypt fails without writes', () async {
    await addIncoming();
    await addUpdate(1);
    var current = true;
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
      decrypt: (key, value) async {
        final result = await LocalStorageCrypto.decrypt(key, value);
        current = false;
        return result;
      },
    );
    await expectLater(
      compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => current,
        authorize: () async => true,
      ),
      throwsStateError,
    );
    expect(await db.query('main_call_checkpoint'), isEmpty);
    expect(await db.query('main_call_pending'), hasLength(1));
  });

  test('compaction rejects late contradictory terminal update', () async {
    await addIncoming();
    await addCheckpoint(status: 'missed');
    await addUpdate(2);
    await addUpdate(3, status: 'ended');
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
    );
    await expectLater(
      compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => true,
      ),
      throwsFormatException,
    );
    expect(await db.query('main_call_pending'), hasLength(2));
    expect(await db.query('main_call_consumed_update'), isEmpty);
    expect((await db.query('main_call_checkpoint')).single['revision'], 1);
  });

  test(
    'policy loss after commit is reported without hiding durable changes',
    () async {
      await addIncoming();
      await addUpdate(1);
      final row = (await db.query('main_call_pending')).single;
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': row['message_id'],
        'digest': row['digest'],
        'accepted_at': 100,
        'dispatched_to_device_id': main,
      });
      var authorized = true;
      final postCommitDao = _PostCommitDao(db, () => authorized = false);
      final compactor = MainCallCompactionFacade(
        dao: postCommitDao,
        keyLoader: () async => key,
      );
      expect(
        await compactor.compact(
          userId: user,
          mainDeviceId: main,
          sourceDeviceId: source,
          callId: 'call',
          sessionCurrent: () => true,
          authorize: () async => authorized,
        ),
        MainCallCompactionResult.compactedPolicyChanged,
      );
      expect(await db.query('main_call_checkpoint'), hasLength(1));
      expect(await db.query('main_call_consumed_update'), hasLength(1));
      expect(await db.query('main_call_pending'), isEmpty);
    },
  );

  test('no incoming returns no eligible work, not authorization', () async {
    await addUpdate(1);
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
    );
    expect(
      await compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => true,
      ),
      MainCallCompactionResult.noUpdates,
    );
    expect(await db.query('main_call_pending'), hasLength(1));
  });

  test('compacts contiguous prefix and later consumes a closed gap', () async {
    await addIncoming();
    await addUpdate(1);
    await addUpdate(3, status: 'ended');
    Future<void> addTombstone(int seq) async {
      final row = (await db.query(
        'main_call_pending',
        where: 'sequence = ?',
        whereArgs: [seq],
      )).single;
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': row['message_id'],
        'digest': row['digest'],
        'accepted_at': 100,
        'dispatched_to_device_id': main,
      });
    }

    await addTombstone(1);
    await addTombstone(3);
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
    );
    Future<MainCallCompactionResult> compact() => compactor.compact(
      userId: user,
      mainDeviceId: main,
      sourceDeviceId: source,
      callId: 'call',
      sessionCurrent: () => true,
      authorize: () async => true,
    );
    expect(await compact(), MainCallCompactionResult.compactedWithGap);
    expect((await db.query('main_call_checkpoint')).single['last_sequence'], 1);
    expect((await db.query('main_call_pending')).single['sequence'], 3);
    expect((await db.query('main_call_consumed_update')).single['sequence'], 1);
    expect(await compact(), MainCallCompactionResult.blockedGap);
    await addUpdate(2);
    await addTombstone(2);
    expect(await compact(), MainCallCompactionResult.compacted);
    expect((await db.query('main_call_checkpoint')).single['last_sequence'], 3);
    expect(await db.query('main_call_pending'), isEmpty);
    expect(await db.query('main_call_consumed_update'), hasLength(3));
    final projected = await read();
    expect((projected.number, projected.status), ('new', 'ended'));
  });

  test('pending sequence overlapping checkpoint fails closed', () async {
    await addIncoming();
    await addCheckpoint();
    await addUpdate(1);
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
    );
    await expectLater(
      compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => true,
      ),
      throwsFormatException,
    );
    expect((await db.query('main_call_checkpoint')).single['last_sequence'], 1);
    expect(await db.query('main_call_pending'), hasLength(1));
    expect(await db.query('main_call_consumed_update'), isEmpty);
  });

  test(
    'a corrupt row beyond gap rejects the entire captured snapshot',
    () async {
      await addIncoming();
      await addUpdate(1);
      await addUpdate(3, status: 'ended');
      await db.update(
        'main_call_pending',
        {'encrypted_payload': await LocalStorageCrypto.encrypt(key, 'corrupt')},
        where: 'sequence = ?',
        whereArgs: [3],
      );
      final compactor = MainCallCompactionFacade(
        dao: dao,
        keyLoader: () async => key,
      );
      await expectLater(
        compactor.compact(
          userId: user,
          mainDeviceId: main,
          sourceDeviceId: source,
          callId: 'call',
          sessionCurrent: () => true,
          authorize: () async => true,
        ),
        throwsFormatException,
      );
      expect(await db.query('main_call_checkpoint'), isEmpty);
      expect(await db.query('main_call_pending'), hasLength(2));
      expect(await db.query('main_call_consumed_update'), isEmpty);
    },
  );

  test('policy changed result takes priority over a remaining gap', () async {
    await addIncoming();
    await addUpdate(1);
    await addUpdate(3, status: 'ended');
    final first = (await db.query(
      'main_call_pending',
      where: 'sequence = ?',
      whereArgs: [1],
    )).single;
    await db.insert('replay_tombstone', {
      'sender_user_id': user,
      'sender_device_id': source,
      'message_id': first['message_id'],
      'digest': first['digest'],
      'accepted_at': 100,
      'dispatched_to_device_id': main,
    });
    var authorized = true;
    final compactor = MainCallCompactionFacade(
      dao: _PostCommitDao(db, () => authorized = false),
      keyLoader: () async => key,
    );
    expect(
      await compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => authorized,
      ),
      MainCallCompactionResult.compactedPolicyChanged,
    );
    expect((await db.query('main_call_checkpoint')).single['last_sequence'], 1);
    expect((await db.query('main_call_pending')).single['sequence'], 3);
  });

  test('compacts a full 64-row contiguous bounded snapshot', () async {
    await addIncoming();
    for (var i = 1; i <= 64; i++) {
      await addUpdate(i);
    }
    final batch = db.batch();
    for (final row in await db.query('main_call_pending')) {
      batch.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': source,
        'message_id': row['message_id'],
        'digest': row['digest'],
        'accepted_at': 100,
        'dispatched_to_device_id': main,
      });
    }
    await batch.commit(noResult: true);
    final compactor = MainCallCompactionFacade(
      dao: dao,
      keyLoader: () async => key,
    );
    expect(
      await compactor.compact(
        userId: user,
        mainDeviceId: main,
        sourceDeviceId: source,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => true,
      ),
      MainCallCompactionResult.compacted,
    );
    expect(
      (await db.query('main_call_checkpoint')).single['last_sequence'],
      64,
    );
    expect(await db.query('main_call_pending'), isEmpty);
    expect(await db.query('main_call_consumed_update'), hasLength(64));
  });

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
