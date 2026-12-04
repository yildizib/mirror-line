// ignore_for_file: prefer_initializing_formals

import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/src/sync/facade/scoped_observation_reader.dart';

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

  /// Captures only the current authenticated Main; no owner IDs escape.
  Future<MainCallObservationReader?> captureCurrent() async {
    var changed = false;
    final subscription = _account.sessionChanges.listen((_) => changed = true);
    try {
      final tokens = await _account.tokenStore.read();
      if (changed ||
          tokens == null ||
          tokens.userId.isEmpty ||
          tokens.deviceId.isEmpty) {
        return null;
      }
      final reader = await capture(
        userId: tokens.userId,
        deviceId: tokens.deviceId,
      );
      return changed ? null : reader;
    } catch (_) {
      return null;
    } finally {
      await subscription.cancel();
    }
  }

  Future<MainCallObservationReader?> capture({
    required String userId,
    required String deviceId,
  }) async {
    final reader = await ScopedObservationReader.capture(
      account: _account,
      dao: _dao,
      keyLoader: _keyLoader,
      userId: userId,
      deviceId: deviceId,
      kind: ScopedObservationKind.call,
    );
    return reader == null ? null : MainCallObservationReader._(reader);
  }
}

class MainCallObservationReader {
  MainCallObservationReader._(this._reader);
  final ScopedObservationReader _reader;
  Future<MainCallObservationPage> read({
    int limit = 50,
    MainCallObservationCursor? before,
  }) async {
    final page = await _reader.read(
      limit: limit,
      before: before == null
          ? null
          : RelayObservationCursor(
              observedAt: before.observedAt,
              senderDeviceId: before.senderDeviceId,
              messageId: before.messageId,
            ),
    );
    final items = page.items
        .map(
          (stored) => MainCallObservationItem(
            RelayCallObservation.decode(utf8.encode(stored.payload)),
            stored.senderDeviceId,
          ),
        )
        .toList(growable: false);
    final next = page.next;
    return MainCallObservationPage(
      List.unmodifiable(items),
      next == null
          ? null
          : MainCallObservationCursor(
              next.observedAt,
              next.senderDeviceId,
              next.messageId,
            ),
    );
  }
}
