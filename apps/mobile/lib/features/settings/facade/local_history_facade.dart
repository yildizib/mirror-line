import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';

final localHistoryFacadeProvider = Provider<LocalHistoryFacade>((ref) {
  return LocalHistoryFacade(
    dao: SyncPersistenceDao(),
    tokenStore: ref.read(accountSessionFacadeProvider).tokenStore,
    onChanged: () async {
      ref.read(historyChangeSignalProvider.notifier).state++;
      final reloads = <Future<void>>[];
      if (ref.exists(callFacadeProvider)) {
        reloads.add(ref.read(callFacadeProvider.notifier).load());
      }
      if (ref.exists(smsFacadeProvider)) {
        reloads.add(ref.read(smsFacadeProvider.notifier).load());
      }
      if (ref.exists(notificationFacadeProvider)) {
        reloads.add(ref.read(notificationFacadeProvider.notifier).load());
      }
      await Future.wait(reloads);
    },
  );
});

class LocalHistoryFacade {
  LocalHistoryFacade({
    required this._dao,
    required this._onChanged,
    required this._tokenStore,
  });

  final SyncPersistenceDao _dao;
  final Future<void> Function() _onChanged;
  final AccountTokenStore _tokenStore;

  Future<AccountTokenSet> _session() async =>
      await _tokenStore.read() ?? (throw StateError('History unavailable'));

  Future<void> _check(AccountTokenSet expected) async {
    final current = await _tokenStore.read();
    if (current == null ||
        current.userId != expected.userId ||
        current.deviceId != expected.deviceId ||
        current.accessToken != expected.accessToken ||
        current.refreshToken != expected.refreshToken) {
      throw StateError('History unavailable');
    }
  }

  Future<int> days() async {
    final session = await _session();
    final value = await _dao.scopedHistoryDays(
      session.userId,
      session.deviceId,
    );
    await _check(session);
    return value;
  }

  Future<int> recordCount() async {
    final session = await _session();
    final value = await _dao.scopedHistoryRecordCount(
      session.userId,
      session.deviceId,
    );
    await _check(session);
    return value;
  }

  Future<void> selectDays(int value) async {
    final policy = LocalHistoryRetention.values.singleWhere(
      (policy) => policy.days == value,
    );
    final session = await _session();
    final removed = await _dao.applyScopedHistoryPolicy(
      session.userId,
      session.deviceId,
      policy,
      beforeCommit: () => _check(session),
    );
    await _check(session);
    if (removed > 0) await _onChanged();
  }

  Future<void> clear() async {
    final session = await _session();
    final removed = await _dao.clearScopedHistory(
      session.userId,
      session.deviceId,
      beforeCommit: () => _check(session),
    );
    await _check(session);
    if (removed > 0) await _onChanged();
  }

  /// Explicit full-device reset; no account session is required.
  Future<void> resetForDevice() async {
    if (await _dao.resetAllDeviceHistory() > 0) await _onChanged();
  }

  Future<void> sweep() async {
    final session = await _tokenStore.read();
    if (session == null) return;
    final removed = await _dao.cleanupScopedHistory(
      session.userId,
      session.deviceId,
      beforeCommit: () => _check(session),
    );
    await _check(session);
    if (removed > 0) await _onChanged();
  }
}
