// ignore_for_file: prefer_initializing_formals
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show internal;
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';

@internal
enum ScopedObservationKind { call, sms }

@internal
class ScopedObservationPage {
  const ScopedObservationPage(this.items, this.next);
  final List<StoredRelayObservation> items;
  final RelayObservationCursor? next;
}

@internal
class ScopedObservationReader {
  ScopedObservationReader._(
    this._account,
    this._dao,
    this._keyLoader,
    this._fence,
    this._userId,
    this._deviceId,
    this._kind,
  );
  final AccountSessionFacade _account;
  final SyncPersistenceDao _dao;
  final Future<SecretKey> Function() _keyLoader;
  final AuthenticatedSessionFence _fence;
  final String _userId, _deviceId;
  final ScopedObservationKind _kind;
  String get _error => _kind == ScopedObservationKind.call
      ? 'Call history unavailable'
      : 'SMS history unavailable';
  static Future<ScopedObservationReader?> capture({
    required AccountSessionFacade account,
    required SyncPersistenceDao dao,
    required Future<SecretKey> Function() keyLoader,
    required String userId,
    required String deviceId,
    required ScopedObservationKind kind,
  }) async {
    try {
      final fence = await account.captureAuthenticatedSession(
        userId: userId,
        deviceId: deviceId,
      );
      if (fence == null) return null;
      final reader = ScopedObservationReader._(
        account,
        dao,
        keyLoader,
        fence,
        userId,
        deviceId,
        kind,
      );
      await reader._checkMain();
      return reader;
    } catch (_) {
      return null;
    }
  }

  Future<void> _check() async {
    if (!await _account.authenticatedSessionCurrent(_fence)) {
      throw StateError(_error);
    }
  }

  Future<void> _checkMain() async {
    await _check();
    final result = await _account.listDevices();
    await _check();
    if (result is! AccountSuccess<List<AccountDevice>> ||
        result.value
                .where(
                  (d) =>
                      d.deviceId == _deviceId &&
                      d.role == 'MAIN' &&
                      d.status == 'ACTIVE',
                )
                .length !=
            1) {
      throw StateError(_error);
    }
  }

  /// Revalidates the captured owner and current Main role after related work.
  Future<void> verifyCurrent() => _checkMain();

  Future<ScopedObservationPage> read({
    int limit = 50,
    RelayObservationCursor? before,
  }) async {
    await _checkMain();
    final rows = await _dao.relayObservations(
      userId: _userId,
      deviceId: _deviceId,
      calls: _kind == ScopedObservationKind.call,
      limit: limit,
      before: before,
    );
    await _check();
    final items = <StoredRelayObservation>[];
    if (rows.isNotEmpty) {
      final key = await _keyLoader();
      await _check();
      for (final row in rows) {
        final sender = row['sender_device_id'];
        if (row['sender_user_id'] != _userId ||
            sender is! String ||
            sender.isEmpty ||
            sender == _deviceId) {
          throw StateError(_error);
        }
        final payload = await LocalStorageCrypto.decrypt(
          key,
          row['encrypted_payload']! as String,
        );
        await _check();
        if (payload == null || payload.isEmpty) throw StateError(_error);
        final stored = StoredRelayObservation.decode(payload);
        final type = _kind == ScopedObservationKind.call
            ? RelayCallObservation.messageType
            : RelaySmsIncomingPayload.messageType;
        if (stored.ownerUserId != _userId ||
            stored.ownerDeviceId != _deviceId ||
            stored.senderUserId != row['sender_user_id'] ||
            stored.senderDeviceId != sender ||
            stored.messageId != row['message_id'] ||
            stored.observedAt != row['observed_at'] ||
            stored.messageType != type) {
          throw StateError(_error);
        }
        items.add(stored);
      }
    }
    await _checkMain();
    final last = rows.isEmpty ? null : rows.last;
    final next = rows.length < limit || last == null
        ? null
        : RelayObservationCursor(
            observedAt: last['observed_at']! as int,
            senderDeviceId: last['sender_device_id']! as String,
            messageId: last['message_id']! as String,
          );
    return ScopedObservationPage(List.unmodifiable(items), next);
  }
}
