import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show listEquals, Uint8List;
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/main_call_update_fold.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_call_checkpoint_reader_facade.dart';
import 'package:mirrorline/features/sync/facade/main_pending_call_reader_facade.dart';

enum MainCallCompactionResult {
  compacted,

  /// A prefix committed, but a higher pending sequence still has a gap.
  compactedWithGap,

  /// The next required sequence is absent; nothing was written.
  blockedGap,

  /// No scoped incoming index or no pending updates were eligible.
  noUpdates,
  staleOrBackpressure,
  compactedPolicyChanged,
}

/// Unwired operation: caller supplies current scoped Main/Source trust policy
/// and a captured local session fence. It cannot independently prove caller
/// policy or make remote role/trust revocation atomic with SQLite.
/// No network ACK or production scheduling.
final class MainCallCompactionFacade {
  MainCallCompactionFacade({
    required SyncPersistenceDao dao,
    Future<SecretKey?> Function()? keyLoader,
    Future<String?> Function(SecretKey, String)? decrypt,
    Future<String> Function(SecretKey, String)? encrypt,
  }) : // Keep lower-layer dependency private to the Facade.
       // ignore: prefer_initializing_formals
       _dao = dao,
       _keyLoader = keyLoader ?? KeyStore.getLocalDatabaseKey,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt,
       _encrypt = encrypt ?? LocalStorageCrypto.encrypt;
  final SyncPersistenceDao _dao;
  final Future<SecretKey?> Function() _keyLoader;
  final Future<String?> Function(SecretKey, String) _decrypt;
  final Future<String> Function(SecretKey, String) _encrypt;

  Future<MainCallCompactionResult> compact({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required String callId,
    required bool Function() sessionCurrent,
    required Future<bool> Function() authorize,
  }) async {
    Future<void> check() async {
      if (!sessionCurrent()) throw StateError('Main session unavailable.');
      if (!await authorize() || !sessionCurrent()) {
        throw StateError('Call compaction unauthorized.');
      }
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
    final snapshot = await _dao.readMainCallSnapshot(
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callToken: token,
    );
    await check();
    if (snapshot == null || snapshot.pending.isEmpty) {
      return MainCallCompactionResult.noUpdates;
    }
    final history = snapshot.history;
    final clearIncoming = await _decrypt(
      key,
      history['encrypted_payload']! as String,
    );
    await check();
    if (clearIncoming == null) throw StateError('Incoming decryption failed.');
    final storedIncoming = StoredRelayObservation.decode(clearIncoming);
    if (storedIncoming.ownerUserId != userId ||
        storedIncoming.ownerDeviceId != mainDeviceId ||
        storedIncoming.senderUserId != userId ||
        storedIncoming.senderDeviceId != sourceDeviceId ||
        storedIncoming.messageId != history['message_id'] ||
        storedIncoming.messageId != snapshot.index['incoming_message_id'] ||
        storedIncoming.observedAt != history['observed_at'] ||
        storedIncoming.observedAt != snapshot.index['observed_at'] ||
        storedIncoming.messageType != RelayCallObservation.messageType) {
      throw StateError('Incoming call metadata mismatch.');
    }
    final incoming = RelayCallObservation.decode(
      utf8.encode(storedIncoming.payload),
    );
    final derived = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: incoming.callId,
    );
    await check();
    if (incoming.callId != callId || !listEquals(token, derived)) {
      throw StateError('Incoming call scope mismatch.');
    }
    final pending = MainPendingCallReaderFacade(
      dao: _dao,
      keyLoader: _keyLoader,
      decrypt: _decrypt,
    );
    final updates = await pending.decodeSnapshot(
      rows: snapshot.pending,
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: callId,
      sessionCurrent: sessionCurrent,
      revalidate: check,
    );
    await check();
    final prior = snapshot.checkpoint;
    var base = beginMainCallFold(incoming);
    var revision = 0;
    if (prior != null) {
      final reader = MainCallCheckpointReaderFacade(
        dao: _dao,
        keyLoader: _keyLoader,
        decrypt: _decrypt,
      );
      final restored = await reader.decodeSnapshot(
        snapshot: (checkpoint: prior, index: snapshot.index, history: history),
        userId: userId,
        mainDeviceId: mainDeviceId,
        sourceDeviceId: sourceDeviceId,
        callId: callId,
        sessionCurrent: sessionCurrent,
        revalidate: check,
      );
      await check();
      base = restored.checkpoint;
      revision = restored.revision;
    }
    var prefixLength = 0;
    var expectedSequence = base.lastSequence + 1;
    for (final row in snapshot.pending) {
      final sequence = row['sequence']! as int;
      if (sequence <= base.lastSequence) {
        throw const FormatException('Pending sequence overlaps checkpoint');
      }
      if (sequence != expectedSequence) break;
      prefixLength++;
      expectedSequence++;
    }
    if (prefixLength == 0) {
      await check();
      return MainCallCompactionResult.blockedGap;
    }
    final hasGap = prefixLength < snapshot.pending.length;
    final result = advanceMainCallFold(base, updates.sublist(0, prefixLength));
    final scope = MainCallCheckpointScope(
      ownerUserId: userId,
      ownerDeviceId: mainDeviceId,
      senderUserId: userId,
      senderDeviceId: sourceDeviceId,
      callToken: token,
      incomingMessageId: storedIncoming.messageId,
    );
    final checkpoint = StoredMainCallCheckpoint(
      scope: scope,
      lastSequence: result.lastSequence,
      revision: revision + 1,
      callId: result.state.callId,
      number: result.state.number,
      contactName: result.state.contactName,
      status: result.state.status,
    );
    final encryptedCheckpoint = await _encrypt(key, checkpoint.encode());
    await check();
    final selected =
        <({Map<String, Object?> pending, String encryptedProof})>[];
    for (final row in snapshot.pending.take(prefixLength)) {
      final proof = StoredMainCallConsumedProof(
        scope: scope,
        sequence: row['sequence']! as int,
        messageId: row['message_id']! as String,
        digest: row['digest']! as Uint8List,
      );
      final encryptedProof = await _encrypt(key, proof.encode());
      await check();
      selected.add((pending: row, encryptedProof: encryptedProof));
    }
    await check();
    final committed = await _dao.compactMainCallPending(
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callToken: token,
      expectedIndex: snapshot.index,
      expectedHistory: history,
      expectedCheckpoint: prior,
      selected: selected,
      encryptedCheckpoint: encryptedCheckpoint,
      admissionCurrent: sessionCurrent,
    );
    if (committed) {
      try {
        await check();
      } catch (_) {
        // A committed local transaction cannot be undone after async policy changes.
        return MainCallCompactionResult.compactedPolicyChanged;
      }
      return hasGap
          ? MainCallCompactionResult.compactedWithGap
          : MainCallCompactionResult.compacted;
    }
    await check();
    return MainCallCompactionResult.staleOrBackpressure;
  }
}
