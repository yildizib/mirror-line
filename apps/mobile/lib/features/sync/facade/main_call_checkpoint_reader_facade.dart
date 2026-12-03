import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/main_call_update_fold.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';

/// Unwired read-only operation; caller must authorize Main/Source roles and
/// trust asynchronously before and after use. Session fence is synchronous.
final class MainCallCheckpointReaderFacade {
  MainCallCheckpointReaderFacade({
    required SyncPersistenceDao dao,
    Future<SecretKey?> Function()? keyLoader,
    Future<String?> Function(SecretKey, String)? decrypt,
  }) : // Keep lower-layer dependency private to the Facade.
       // ignore: prefer_initializing_formals
       _dao = dao,
       _keyLoader = keyLoader ?? KeyStore.getLocalDatabaseKey,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt;
  final SyncPersistenceDao _dao;
  final Future<SecretKey?> Function() _keyLoader;
  final Future<String?> Function(SecretKey, String) _decrypt;

  Future<({MainCallFoldCheckpoint checkpoint, int revision})?> read({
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
    final snapshot = await _dao.readMainCallCheckpoint(
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callToken: token,
    );
    check();
    if (snapshot == null) return null;
    return decodeSnapshot(
      snapshot: snapshot,
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: callId,
      sessionCurrent: sessionCurrent,
    );
  }

  /// Facade-only validation of checkpoint/index/history captured together.
  Future<({MainCallFoldCheckpoint checkpoint, int revision})> decodeSnapshot({
    required ({
      Map<String, Object?> checkpoint,
      Map<String, Object?> index,
      Map<String, Object?> history,
    })
    snapshot,
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required String callId,
    required bool Function() sessionCurrent,
    Future<void> Function()? revalidate,
  }) async {
    Future<void> check() async {
      if (!sessionCurrent()) throw StateError('Main session unavailable.');
      if (revalidate != null) await revalidate();
      if (!sessionCurrent()) throw StateError('Main session unavailable.');
    }

    await check();
    final key = await _keyLoader();
    await check();
    if (key == null) throw StateError('Local database key unavailable.');
    final token = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: callId,
    );
    await check();
    final row = snapshot.checkpoint;
    if (row['owner_user_id'] != userId ||
        row['owner_device_id'] != mainDeviceId ||
        row['sender_user_id'] != userId ||
        row['sender_device_id'] != sourceDeviceId ||
        row['call_token'] is! Uint8List ||
        !listEquals(row['call_token'] as Uint8List, token)) {
      throw StateError('Checkpoint scope mismatch.');
    }
    final history = snapshot.history;
    final clearIncoming = await _decrypt(
      key,
      history['encrypted_payload']! as String,
    );
    await check();
    if (clearIncoming == null) throw StateError('Incoming decryption failed.');
    final incomingWrapper = StoredRelayObservation.decode(clearIncoming);
    if (incomingWrapper.ownerUserId != userId ||
        incomingWrapper.ownerDeviceId != mainDeviceId ||
        incomingWrapper.senderUserId != userId ||
        incomingWrapper.senderDeviceId != sourceDeviceId ||
        incomingWrapper.messageId != row['incoming_message_id'] ||
        incomingWrapper.messageId != snapshot.index['incoming_message_id'] ||
        incomingWrapper.messageId != history['message_id'] ||
        incomingWrapper.observedAt != history['observed_at'] ||
        incomingWrapper.observedAt != snapshot.index['observed_at'] ||
        incomingWrapper.messageType != RelayCallObservation.messageType) {
      throw StateError('Incoming call metadata mismatch.');
    }
    final incoming = RelayCallObservation.decode(
      utf8.encode(incomingWrapper.payload),
    );
    final incomingToken = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: incoming.callId,
    );
    await check();
    if (incoming.callId != callId || !listEquals(token, incomingToken)) {
      throw StateError('Incoming call scope mismatch.');
    }
    final clear = await _decrypt(key, row['encrypted_payload']! as String);
    await check();
    if (clear == null) throw StateError('Checkpoint decryption failed.');
    final stored = StoredMainCallCheckpoint.decode(clear);
    final scope = MainCallCheckpointScope(
      ownerUserId: row['owner_user_id']! as String,
      ownerDeviceId: row['owner_device_id']! as String,
      senderUserId: row['sender_user_id']! as String,
      senderDeviceId: row['sender_device_id']! as String,
      callToken: token,
      incomingMessageId: row['incoming_message_id']! as String,
    );
    if (!stored.matches(
          scope: scope,
          lastSequence: row['last_sequence']! as int,
          revision: row['revision']! as int,
        ) ||
        stored.callId != incoming.callId) {
      throw StateError('Checkpoint metadata mismatch.');
    }
    final storedToken = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: stored.callId,
    );
    await check();
    if (!listEquals(token, storedToken)) {
      throw StateError('Checkpoint scope mismatch.');
    }
    final checkpoint = restoreMainCallFold(
      incoming: incoming,
      lastSequence: stored.lastSequence,
      callId: stored.callId,
      number: stored.number,
      contactName: stored.contactName,
      status: stored.status,
    );
    await check();
    return (checkpoint: checkpoint, revision: stored.revision);
  }
}
