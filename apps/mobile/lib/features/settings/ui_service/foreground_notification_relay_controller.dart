import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';

final foregroundNotificationRelayControllerProvider =
    ChangeNotifierProvider.autoDispose<ForegroundNotificationRelayController>(
      (ref) => ForegroundNotificationRelayController(ref),
    );

/// Route-scoped orchestration; the transport and trust checks remain in the facade.
class ForegroundNotificationRelayController extends ChangeNotifier {
  ForegroundNotificationRelayController(this._ref)
    : _consent = _ref.read(foregroundNotificationConsentProvider) {
    _consent.addListener(_changed);
  }
  final Ref _ref;
  final ForegroundNotificationConsentController _consent;
  NotificationRelayCoordinator? _coordinator;
  Future<bool> _cleanup = Future.value(true);
  int _generation = 0;
  bool _disposed = false;
  bool _busy = false;
  bool _failed = false;
  bool get active => _consent.active;
  bool get failed => _failed || _consent.failed;
  bool get notQueued => _consent.notQueued;
  bool get hasHeld => _consent.hasHeld;
  bool get heldUnknown => _consent.inspectionFailed;
  bool get busy => _busy;
  String? get selectedPackage => _consent.selectedPackage;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> start(String packageName) async {
    if (_disposed ||
        _busy ||
        packageName.isEmpty ||
        !_ref.read(selectedPackagesProvider).contains(packageName)) {
      return false;
    }
    final generation = ++_generation;
    _busy = true;
    _failed = false;
    notifyListeners();
    try {
      if (!await _cleanup || _disposed || generation != _generation) {
        return false;
      }
      final coordinator = await _ref.read(
        notificationRelayCoordinatorProvider.future,
      );
      if (_disposed || generation != _generation || coordinator == null) {
        return false;
      }
      _coordinator = coordinator;
      final scope = await coordinator.scopeFor(packageName);
      if (_disposed || generation != _generation || scope == null) return false;
      if (!await scope.sessionCurrent()) return false;
      if (_disposed ||
          generation != _generation ||
          !_ref.read(selectedPackagesProvider).contains(packageName)) {
        return false;
      }
      _consent.start(
        packageName: packageName,
        userId: scope.userId,
        deviceId: scope.deviceId,
        peerId: scope.peerId,
        sessionCurrent: scope.sessionCurrent,
      );
      return _consent.active;
    } catch (_) {
      return false;
    } finally {
      if (!_disposed && generation == _generation) {
        _busy = false;
        _failed = !_consent.active;
        notifyListeners();
      }
    }
  }

  Future<void> retry() async {
    if (_disposed ||
        _busy ||
        !_consent.active ||
        !_consent.hasHeld ||
        _coordinator == null) {
      return;
    }
    final generation = _generation;
    _busy = true;
    notifyListeners();
    try {
      final available = await _coordinator!.hasRetryableHeld();
      if (_disposed || generation != _generation || !_consent.active) {
        return;
      }
      if (available) await _coordinator!.flushHeld();
    } catch (_) {
      // Recheck durable guarded rows below; do not infer a retry succeeded.
    } finally {
      if (!_disposed && generation == _generation && _consent.active) {
        try {
          final held = await _coordinator!.hasRetryableHeld();
          if (!_disposed && generation == _generation && _consent.active) {
            _consent.setHeld(held);
          }
        } catch (_) {
          if (!_disposed && generation == _generation && _consent.active) {
            _consent.reportInspectionFailure();
          }
        }
        if (!_disposed && generation == _generation) {
          _busy = false;
          notifyListeners();
        }
      }
    }
  }

  void stop({bool notify = true}) {
    _generation++;
    _consent.stop(notify: notify);
    _busy = false;
    final coordinator = _coordinator;
    if (coordinator != null) {
      _cleanup = _cleanup.then((_) async {
        try {
          await coordinator.discardHeld();
          return true;
        } catch (_) {
          return false;
        }
      });
    }
    if (notify && !_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _consent.removeListener(_changed);
    stop(notify: false);
    _disposed = true;
    super.dispose();
  }
}
