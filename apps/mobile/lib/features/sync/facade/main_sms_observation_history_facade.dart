// ignore_for_file: prefer_initializing_formals

import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/src/sync/facade/scoped_observation_reader.dart';

class MainSmsObservationCursor {
  const MainSmsObservationCursor(
    this.observedAt,
    this.senderDeviceId,
    this.messageId,
  );
  final int observedAt;
  final String senderDeviceId, messageId;
}

class MainSmsObservationItem {
  const MainSmsObservationItem(
    this.event,
    this.senderDeviceId,
    this.sourceLabel,
  );
  final RelaySmsIncomingPayload event;
  final String senderDeviceId;
  final String? sourceLabel;
}

class MainSmsObservationPage {
  const MainSmsObservationPage(this.items, this.next);
  final List<MainSmsObservationItem> items;
  final MainSmsObservationCursor? next;
}

class MainSmsObservationHistoryFacade {
  MainSmsObservationHistoryFacade({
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
  Future<MainSmsObservationReader?> captureCurrent() async {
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

  Future<MainSmsObservationReader?> capture({
    required String userId,
    required String deviceId,
  }) async {
    final reader = await ScopedObservationReader.capture(
      account: _account,
      dao: _dao,
      keyLoader: _keyLoader,
      userId: userId,
      deviceId: deviceId,
      kind: ScopedObservationKind.sms,
    );
    return reader == null
        ? null
        : MainSmsObservationReader._(reader, _account, userId, deviceId);
  }
}

class MainSmsObservationReader {
  MainSmsObservationReader._(
    this._reader,
    this._account,
    this._user,
    this._device,
  );
  final ScopedObservationReader _reader;
  final AccountSessionFacade _account;
  final String _user, _device;
  Future<MainSmsObservationPage> read({
    int limit = 50,
    MainSmsObservationCursor? before,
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
    final labels = await _account.resolveActiveSourceLabels(
      userId: _user,
      deviceId: _device,
      sourceDeviceIds: page.items.map((item) => item.senderDeviceId).toSet(),
    );
    await _reader.verifyCurrent();
    final items = page.items
        .map(
          (stored) => MainSmsObservationItem(
            RelaySmsIncomingPayload.decode(utf8.encode(stored.payload)),
            stored.senderDeviceId,
            labels[stored.senderDeviceId],
          ),
        )
        .toList(growable: false);
    final next = page.next;
    return MainSmsObservationPage(
      List.unmodifiable(items),
      next == null
          ? null
          : MainSmsObservationCursor(
              next.observedAt,
              next.senderDeviceId,
              next.messageId,
            ),
    );
  }
}
