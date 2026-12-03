import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_update.dart';

/// Unwired local reader. Caller owns async role/trust authorization and must
/// provide an already captured, synchronous session-generation fence.
final class MainPendingCallReaderFacade {
  MainPendingCallReaderFacade({
    required SyncPersistenceDao dao,
    Future<SecretKey?> Function()? keyLoader,
    Future<String?> Function(SecretKey, String)? decrypt,
  }) : // Keep the lower-layer dependency private to the Facade.
       // ignore: prefer_initializing_formals
       _dao = dao,
       _keyLoader = keyLoader ?? KeyStore.getLocalDatabaseKey,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt;

  final SyncPersistenceDao _dao;
  final Future<SecretKey?> Function() _keyLoader;
  final Future<String?> Function(SecretKey, String) _decrypt;

  /// Returns only RelayCallStatus/RelayCallInfo, in Source sequence order.
  /// Corruption or loss of session rejects the entire snapshot.
  Future<List<Object>> read({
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
    final rows = await _dao.readMainCallPending(
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callToken: token,
    );
    check();
    return decodeSnapshot(
      rows: rows,
      userId: userId,
      mainDeviceId: mainDeviceId,
      sourceDeviceId: sourceDeviceId,
      callId: callId,
      sessionCurrent: sessionCurrent,
    );
  }

  /// Facade-only validation of a captured DAO-scoped snapshot.
  Future<List<Object>> decodeSnapshot({
    required List<Map<String, Object?>> rows,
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
    if (rows.length > 64) throw StateError('Pending call limit exceeded.');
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
    final result = <Object>[];
    var previousSequence = 0;
    for (final row in rows) {
      if (row['owner_user_id'] != userId ||
          row['owner_device_id'] != mainDeviceId ||
          row['sender_user_id'] != userId ||
          row['sender_device_id'] != sourceDeviceId ||
          row['call_token'] is! Uint8List ||
          !listEquals(row['call_token'] as Uint8List, token) ||
          row['sequence'] is! int ||
          (row['sequence']! as int) <= previousSequence) {
        throw StateError('Pending call scope mismatch.');
      }
      previousSequence = row['sequence']! as int;
      await check();
      final clear = await _decrypt(key, row['encrypted_payload']! as String);
      await check();
      if (clear == null) throw StateError('Pending call decryption failed.');
      final wrapper = StoredMainCallUpdate.decode(clear);
      if (!wrapper.matches(
        ownerUserId: row['owner_user_id']! as String,
        ownerDeviceId: row['owner_device_id']! as String,
        senderUserId: row['sender_user_id']! as String,
        senderDeviceId: row['sender_device_id']! as String,
        messageId: row['message_id']! as String,
        messageType: wrapper.messageType,
        callToken: row['call_token']! as Uint8List,
        digest: row['digest']! as Uint8List,
        createdAt: row['created_at']! as int,
        sequence: row['sequence']! as int,
        notAfter: row['deadline']! as int,
      )) {
        throw StateError('Pending call metadata mismatch.');
      }
      final update = switch (wrapper.messageType) {
        RelayCallStatus.messageType => RelayCallStatus.decode(
          utf8.encode(wrapper.payload),
        ),
        RelayCallInfo.messageType => RelayCallInfo.decode(
          utf8.encode(wrapper.payload),
        ),
        _ => throw StateError('Invalid pending call type.'),
      };
      final updateCallId = switch (update) {
        RelayCallStatus value => value.callId,
        RelayCallInfo value => value.callId,
        _ => throw StateError('Invalid pending call type.'),
      };
      final derived = await CallScopeToken.deriveMain(
        localKey: key,
        ownerUserId: userId,
        mainDeviceId: mainDeviceId,
        sourceDeviceId: sourceDeviceId,
        callId: updateCallId,
      );
      await check();
      if (updateCallId != callId || !listEquals(token, derived)) {
        throw StateError('Pending call scope mismatch.');
      }
      result.add(update);
    }
    await check();
    return List.unmodifiable(result);
  }
}
