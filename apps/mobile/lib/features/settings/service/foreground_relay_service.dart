import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';

final selectedPackagesServiceProvider = Provider<Set<String>>(
  (ref) => ref.watch(watchedAppsProvider),
);

final selectedPackagesActionsServiceProvider =
    Provider<SelectedPackagesActionsService>(
      SelectedPackagesActionsService.new,
    );

class SelectedPackagesActionsService {
  SelectedPackagesActionsService(this._ref);
  final Ref _ref;

  Future<void> load() => _ref.read(watchedAppsProvider.notifier).load();
  Future<bool> setSelected(String packageName, bool selected) =>
      _ref.read(watchedAppsProvider.notifier).setWatched(packageName, selected);
}

final foregroundRelayServiceProvider =
    Provider.autoDispose<ForegroundRelayService>(ForegroundRelayService.new);

class ForegroundRelayScope {
  const ForegroundRelayScope({
    required this.userId,
    required this.deviceId,
    required this.peerId,
    required this.sessionCurrent,
  });
  final String userId, deviceId, peerId;
  final Future<bool> Function() sessionCurrent;
}

class ForegroundRelayService {
  ForegroundRelayService(this._ref);
  final Ref _ref;
  NotificationRelayCoordinator? _coordinator;
  NotificationRelayCoordinator? _pending;
  int _generation = 0;

  Future<ForegroundRelayScope?> scopeFor(String package) async {
    final generation = ++_generation;
    _coordinator = null;
    _pending = null;
    final coordinator = await _ref.read(
      notificationRelayCoordinatorProvider.future,
    );
    if (generation != _generation || coordinator == null) return null;
    _pending = coordinator;
    try {
      final scope = await coordinator.scopeFor(package);
      if (generation != _generation ||
          scope == null ||
          !await scope.sessionCurrent() ||
          generation != _generation) {
        return null;
      }
      _coordinator = coordinator;
      return ForegroundRelayScope(
        userId: scope.userId,
        deviceId: scope.deviceId,
        peerId: scope.peerId,
        sessionCurrent: scope.sessionCurrent,
      );
    } finally {
      if (generation == _generation) _pending = null;
    }
  }

  Future<bool> hasRetryableHeld() => _coordinator!.hasRetryableHeld();
  Future<int> flushHeld() => _coordinator!.flushHeld();
  Future<void> discardHeld() async {
    _generation++;
    final coordinator = _pending ?? _coordinator;
    _pending = null;
    if (coordinator == null) return;
    try {
      await coordinator.discardHeld();
      if (identical(_coordinator, coordinator)) _coordinator = null;
    } catch (_) {
      _coordinator = coordinator;
      rethrow;
    }
  }
}
