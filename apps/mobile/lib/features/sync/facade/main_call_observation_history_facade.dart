// ignore_for_file: prefer_initializing_formals

import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';

class MainCallObservationCursor {
  const MainCallObservationCursor(
    this.observedAt,
    this.senderDeviceId,
    this.messageId,
  );
  final int observedAt;
  final String senderDeviceId, messageId;
}

class MainCallObservationItem {
  const MainCallObservationItem(this.event, this.senderDeviceId);
  final RelayCallObservation event;
  final String senderDeviceId;
}

class MainCallObservationPage {
  const MainCallObservationPage(this.items, this.next);
  final List<MainCallObservationItem> items;
  final MainCallObservationCursor? next;
}

class MainCallObservationHistoryFacade {
  MainCallObservationHistoryFacade({
    required AccountSessionFacade account,
    required SyncPersistenceDao dao,
    Future<SecretKey> Function()? keyLoader,
  }) : _account = account,
       _dao = dao,
       _keyLoader = keyLoader ?? KeyStore.ensureLocalDatabaseKey;
  final AccountSessionFacade _account;
  final SyncPersistenceDao _dao;
  final Future<SecretKey> Function() _keyLoader;
  Future<MainCallObservationReader?> capture({
    required String userId,
    required String deviceId,
  }) async {
    try {
      final fence = await _account.captureAuthenticatedSession(
        userId: userId,
        deviceId: deviceId,
      );
      if (fence == null) return null;
      final reader = MainCallObservationReader._(
        _account,
        _dao,
        _keyLoader,
        fence,
        userId,
        deviceId,
      );
      await reader._checkMain();
      return reader;
    } catch (_) {
      return null;
    }
  }
}

class MainCallObservationReader {
  MainCallObservationReader._(
    this._account,
    this._dao,
    this._keyLoader,
    this._fence,
    this._userId,
    this._deviceId,
  );
  final AccountSessionFacade _account;
  final SyncPersistenceDao _dao;
  final Future<SecretKey> Function() _keyLoader;
  final AuthenticatedSessionFence _fence;
  final String _userId, _deviceId;
  Future<void> _check() async {
    if (!await _account.authenticatedSessionCurrent(_fence)) {
      throw StateError('Call history unavailable');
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
      throw StateError('Call history unavailable');
    }
  }

  Future<MainCallObservationPage> read({
    int limit = 50,
    MainCallObservationCursor? before,
  }) async {
    await _checkMain();
    final rows = await _dao.relayObservations(
      userId: _userId,
      deviceId: _deviceId,
      calls: true,
      limit: limit,
      before: before == null
          ? null
          : RelayObservationCursor(
              observedAt: before.observedAt,
              senderDeviceId: before.senderDeviceId,
              messageId: before.messageId,
            ),
    );
    await _check();
    final items = <MainCallObservationItem>[];
    if (rows.isNotEmpty) {
      final key = await _keyLoader();
      await _check();
      for (final row in rows) {
        final sender = row['sender_device_id'];
        if (row['sender_user_id'] != _userId ||
            sender is! String ||
            sender.isEmpty ||
            sender == _deviceId) {
          throw StateError('Call history unavailable');
        }
        final payload = await LocalStorageCrypto.decrypt(
          key,
          row['encrypted_payload']! as String,
        );
        await _check();
        if (payload == null || payload.isEmpty) {
          throw StateError('Call history unavailable');
        }
        final stored = StoredRelayObservation.decode(payload);
        if (stored.ownerUserId != _userId ||
            stored.ownerDeviceId != _deviceId ||
            stored.senderUserId != row['sender_user_id'] ||
            stored.senderDeviceId != sender ||
            stored.messageId != row['message_id'] ||
            stored.observedAt != row['observed_at'] ||
            stored.messageType != RelayCallObservation.messageType) {
          throw StateError('Call history unavailable');
        }
        final event = RelayCallObservation.decode(utf8.encode(stored.payload));
        if (event.observedAt != row['observed_at']) {
          throw StateError('Call history unavailable');
        }
        items.add(MainCallObservationItem(event, sender));
      }
    }
    await _checkMain();
    final last = rows.isEmpty ? null : rows.last;
    final next = rows.length < limit || last == null
        ? null
        : MainCallObservationCursor(
            last['observed_at']! as int,
            last['sender_device_id']! as String,
            last['message_id']! as String,
          );
    return MainCallObservationPage(List.unmodifiable(items), next);
  }
}
