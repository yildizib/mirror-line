import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/relay_notification_payload.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart'
    show RelayMailboxException;

class NotificationRelayScope {
  const NotificationRelayScope({
    required this.userId,
    required this.deviceId,
    required this.peerId,
    required this.sessionCurrent,
  });
  final String userId;
  final String deviceId;
  final String peerId;
  final Future<bool> Function() sessionCurrent;
}

final notificationRelayCoordinatorProvider =
    FutureProvider<NotificationRelayCoordinator?>((ref) async {
      final account = ref.watch(accountSessionFacadeProvider);
      final keys = await ref.watch(keyLifecycleFacadeProvider.future);
      final relay = await ref.watch(encryptedRelayFacadeProvider.future);
      final tokens = await account.tokenStore.read();
      if (keys == null ||
          relay == null ||
          tokens == null ||
          keys.userId != tokens.userId ||
          keys.deviceId != tokens.deviceId) {
        return null;
      }
      final coordinator = NotificationRelayCoordinator(
        account: account,
        keys: keys,
        relay: relay,
        dao: ref.read(encryptedRelayDaoProvider),
        consent: ref.read(foregroundNotificationConsentProvider),
        tokens: tokens,
        watched: (package) =>
            ref.read(watchedAppsProvider.notifier).isWatched(package),
      );
      await coordinator.discardHeld();
      ref.onDispose(coordinator.dispose);
      return coordinator;
    });

enum NotificationRelayFailureKind { notQueued, held }

class NotificationRelayFailure implements Exception {
  const NotificationRelayFailure(this.kind);
  final NotificationRelayFailureKind kind;
}

/// Foreground-only product relay. No background scheduling or implicit consent.
class NotificationRelayCoordinator {
  NotificationRelayCoordinator({
    required this.account,
    required this.keys,
    required this.relay,
    required this.dao,
    required this.consent,
    required this.tokens,
    required this.watched,
  });
  final AccountSessionFacade account;
  final KeyLifecycleFacade keys;
  final EncryptedRelayFacade relay;
  final SyncPersistenceDao dao;
  final ForegroundNotificationConsentController consent;
  final AccountTokenSet tokens;
  final bool Function(String packageName) watched;
  final _guards = <String, Future<bool> Function()>{};
  Future<void> _serial = Future.value();
  bool _disposed = false;

  Future<bool> _sessionCurrent() async {
    final current = await account.tokenStore.read();
    return !_disposed &&
        current != null &&
        current.userId == tokens.userId &&
        current.deviceId == tokens.deviceId &&
        current.accessToken == tokens.accessToken &&
        current.refreshToken == tokens.refreshToken;
  }

  Future<NotificationRelayScope?> scopeFor(String packageName) async {
    if (packageName.isEmpty ||
        !watched(packageName) ||
        !await _sessionCurrent()) {
      return null;
    }
    final result = await account.listDevices();
    if (result is! AccountSuccess<List<AccountDevice>>) return null;
    final local = result.value.where(
      (d) =>
          d.deviceId == tokens.deviceId &&
          d.role == 'SOURCE' &&
          d.status == 'ACTIVE',
    );
    final mains = result.value
        .where((d) => d.role == 'MAIN' && d.status == 'ACTIVE')
        .toList();
    if (local.length != 1 || mains.length != 1) return null;
    try {
      await keys.trustedPeerKey(mains.single.deviceId);
    } catch (_) {
      return null;
    }
    if (!watched(packageName) || !await _sessionCurrent()) return null;
    return NotificationRelayScope(
      userId: tokens.userId,
      deviceId: tokens.deviceId,
      peerId: mains.single.deviceId,
      sessionCurrent: _sessionCurrent,
    );
  }

  Future<void> sendCaptured(
    Map<dynamic, dynamic> native, {
    required int expectedGeneration,
  }) async {
    var queued = false;
    try {
      final generation = expectedGeneration;
      if (consent.generation != generation) {
        throw StateError('Notification relay unavailable');
      }
      final payload = RelayNotificationPayload.fromNative(native);
      payload.validateAt(DateTime.now());
      final action = _serial.then((_) async {
        final scope = await scopeFor(payload.packageName);
        if (scope == null) throw StateError('Notification relay unavailable');
        Future<bool> guard() async =>
            watched(payload.packageName) &&
            await consent.consentCurrent(
              packageName: payload.packageName,
              userId: scope.userId,
              deviceId: scope.deviceId,
              peerId: scope.peerId,
              leaseGeneration: generation,
            );
        Future<void> requireConsent() async {
          if (!await guard()) {
            throw StateError('Notification relay unavailable');
          }
        }

        await requireConsent();
        final id = await relay.enqueue(
          peerDeviceId: scope.peerId,
          messageType: RelayNotificationPayload.messageType,
          plaintext: payload.encode(),
          beforeStore: requireConsent,
        );
        queued = true;
        _guards[id] = guard;
        await relay.flushForegroundNotifications(guards: Map.of(_guards));
      });
      _serial = action.then<void>((_) {}, onError: (_) {});
      await action;
    } catch (_) {
      throw NotificationRelayFailure(
        queued
            ? NotificationRelayFailureKind.held
            : NotificationRelayFailureKind.notQueued,
      );
    }
  }

  Future<bool> hasRetryableHeld() async {
    final rows = await dao.pendingEnvelopes(
      'outbox',
      userId: tokens.userId,
      deviceId: tokens.deviceId,
      messageType: RelayNotificationPayload.messageType,
    );
    for (final row in rows) {
      final guard = _guards[row.messageId];
      if (guard != null && await guard()) return true;
    }
    return false;
  }

  Future<int> flushHeld() async {
    final action = _serial.then(
      (_) => relay.flushForegroundNotifications(guards: Map.of(_guards)),
    );
    _serial = action.then<void>((_) {}, onError: (_) {});
    return action;
  }

  Future<NotificationPullResult> receive({
    required Future<bool> Function() foregroundCurrent,
  }) async {
    Future<void> check() async {
      if (!await foregroundCurrent() || !await _sessionCurrent()) {
        throw StateError('Notification relay unavailable');
      }
    }

    await check();
    final result = await account.listDevices();
    if (result is! AccountSuccess<List<AccountDevice>>) {
      throw StateError('Notification relay unavailable');
    }
    await check();
    final local = result.value.where(
      (d) =>
          d.deviceId == tokens.deviceId &&
          d.role == 'MAIN' &&
          d.status == 'ACTIVE',
    );
    if (local.length != 1) throw StateError('Notification relay unavailable');
    final preferences = await SharedPreferences.getInstance();
    final cursorKey =
        'notification_relay_cursor_${sha256.convert(utf8.encode('${tokens.userId}:${tokens.deviceId}'))}';
    await check();
    final savedCursor = preferences.getString(cursorKey);
    try {
      return await relay.pullForegroundNotifications(
        initialCursor: savedCursor,
        saveCursor: (cursor) async {
          await check();
          final success = cursor == null
              ? await preferences.remove(cursorKey)
              : await preferences.setString(cursorKey, cursor);
          if (!success) throw StateError('Notification relay unavailable');
        },
        notifications: NotificationEventDao(),
        beforeOperation: check,
        allowSender: (id) async {
          await check();
          final current = await account.listDevices();
          if (current is! AccountSuccess<List<AccountDevice>>) {
            throw StateError('Notification relay unavailable');
          }
          await check();
          final activeMain = current.value.any(
            (d) =>
                d.deviceId == tokens.deviceId &&
                d.role == 'MAIN' &&
                d.status == 'ACTIVE',
          );
          final activeSource = current.value.any(
            (d) =>
                d.deviceId == id && d.role == 'SOURCE' && d.status == 'ACTIVE',
          );
          if (!activeMain || !activeSource) return false;
          try {
            await keys.trustedPeerKey(id);
            return await _sessionCurrent();
          } on KeyLifecycleException catch (error) {
            if (error.code == 'NETWORK_UNAVAILABLE' ||
                error.code.startsWith('AUTH_')) {
              rethrow;
            }
            return false;
          }
        },
      );
    } on RelayMailboxException catch (error) {
      if (error.code == 'MAILBOX_CURSOR_INVALID') {
        await preferences.remove(cursorKey);
      }
      rethrow;
    }
  }

  Future<void> discardHeld() async {
    await _serial;
    _guards.clear();
    await dao.discardNotificationOutbox(
      userId: tokens.userId,
      deviceId: tokens.deviceId,
    );
  }

  void dispose() {
    _disposed = true;
    consent.stop();
    unawaited(discardHeld());
  }
}
