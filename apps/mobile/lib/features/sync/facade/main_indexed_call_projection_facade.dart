import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/main_call_update_fold.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_pending_call_reader_facade.dart';
import 'package:mirrorline/features/sync/facade/main_call_checkpoint_reader_facade.dart';

/// Unwired read-only projection. Caller owns asynchronous role/trust checks.
final class MainIndexedCallProjectionFacade {
  MainIndexedCallProjectionFacade({
    required SyncPersistenceDao dao,
    required MainPendingCallReaderFacade pending,
    Future<SecretKey?> Function()? keyLoader,
    Future<String?> Function(SecretKey, String)? decrypt,
  }) : // Keep lower-layer dependencies private to the Facade.
       // ignore: prefer_initializing_formals
       _dao = dao,
       // ignore: prefer_initializing_formals
       _pending = pending,
       _keyLoader = keyLoader ?? KeyStore.getLocalDatabaseKey,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt;
  final SyncPersistenceDao _dao;
  final MainPendingCallReaderFacade _pending;
  final Future<SecretKey?> Function() _keyLoader;
  final Future<String?> Function(SecretKey, String) _decrypt;

  Future<MainCallUpdateFold?> read({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required String callId,
    required bool Function() sessionCurrent,
  }) async {
    void check() {
      if (!sessionCurrent()) throw StateError('Main session unavailable.');
    }

    check();
    final key = await _keyLoader();
    check();
    if (key == null) throw StateError('Local database key unavailable.');
    final token = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: callId,
    );
    check();
    final row = await _dao.readMainCallSnapshot(
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callToken: token,
    );
    check();
    if (row == null) return null;
    final history = row.history;
    final clear = await _decrypt(key, history['encrypted_payload']! as String);
    check();
    if (clear == null) throw StateError('Call history decryption failed.');
    final stored = StoredRelayObservation.decode(clear);
    if (stored.ownerUserId != userId ||
        stored.ownerDeviceId != mainDeviceId ||
        stored.senderUserId != userId ||
        stored.senderDeviceId != sourceDeviceId ||
        stored.messageId != history['message_id'] ||
        stored.messageId != row.index['incoming_message_id'] ||
        stored.observedAt != history['observed_at'] ||
        stored.observedAt != row.index['observed_at'] ||
        stored.messageType != RelayCallObservation.messageType) {
      throw StateError('Call history metadata mismatch.');
    }
    final incoming = RelayCallObservation.decode(utf8.encode(stored.payload));
    final derived = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: incoming.callId,
    );
    check();
    if (incoming.callId != callId || !listEquals(token, derived)) {
      throw StateError('Call scope mismatch.');
    }
    final updates = await _pending.decodeSnapshot(
      rows: row.pending,
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: callId,
      sessionCurrent: sessionCurrent,
    );
    check();
    final checkpointRow = row.checkpoint;
    final MainCallUpdateFold result;
    if (checkpointRow == null) {
      result = foldMainCallUpdates(incoming, updates);
    } else {
      final reader = MainCallCheckpointReaderFacade(
        dao: _dao,
        keyLoader: _keyLoader,
        decrypt: _decrypt,
      );
      final restored = await reader.decodeSnapshot(
        snapshot: (
          checkpoint: checkpointRow,
          index: row.index,
          history: row.history,
        ),
        userId: userId,
        mainDeviceId: mainDeviceId,
        sourceDeviceId: sourceDeviceId,
        callId: callId,
        sessionCurrent: sessionCurrent,
      );
      check();
      result = advanceMainCallFold(restored.checkpoint, updates).state;
    }
    check();
    return result;
  }
}
