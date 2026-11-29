import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';

final localHistoryFacadeProvider = Provider<LocalHistoryFacade>((ref) {
  return LocalHistoryFacade(
    dao: SyncPersistenceDao(),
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
  LocalHistoryFacade({required this._dao, required this._onChanged});

  final SyncPersistenceDao _dao;
  final Future<void> Function() _onChanged;

  Future<int> days() async => (await _dao.historyPolicy()).days;

  Future<int> recordCount() => _dao.historyRecordCount();

  Future<void> selectDays(int value) async {
    final policy = LocalHistoryRetention.values.singleWhere(
      (policy) => policy.days == value,
    );
    if (await _dao.applyHistoryPolicy(policy) > 0) await _onChanged();
  }

  Future<void> clear() async {
    if (await _dao.clearHistory() > 0) await _onChanged();
  }

  Future<void> sweep() async {
    if (await _dao.cleanupHistory() > 0) await _onChanged();
  }
}
