import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';

final mainNotificationOnboardingControllerProvider =
    ChangeNotifierProvider.autoDispose<MainNotificationOnboardingController>(
      (ref) => MainNotificationOnboardingController(
        ref.read(permissionStatusFacadeProvider),
      ),
    );

/// Controls only the Main device's notification-display permission.
class MainNotificationOnboardingController extends ChangeNotifier {
  MainNotificationOnboardingController(this._facade);

  final PermissionStatusFacade _facade;
  PermissionState? permission;
  bool busy = false;
  bool settingsFailed = false;
  bool hasResult = false;
  bool _disposed = false;
  int _generation = 0;
  bool _refreshPending = false;

  Future<void> load() => _readStatus();
  Future<void> refreshOnResume() {
    if (_disposed) return Future.value();
    if (busy) {
      _refreshPending = true;
      return Future.value();
    }
    return _readStatus();
  }

  Future<void> request() async {
    if (busy || _disposed) return;
    final generation = _begin();
    hasResult = true;
    notifyListeners();
    await _facade.requestNotifications();
    if (!_isCurrent(generation)) return;
    await _finishRead(generation);
  }

  Future<void> openSettings() async {
    if (busy || _disposed) return;
    final generation = _begin();
    settingsFailed = false;
    notifyListeners();
    final opened = await _facade.openSettings();
    if (!_isCurrent(generation)) return;
    settingsFailed = !opened;
    await _finishRead(generation);
  }

  Future<void> _readStatus() async {
    if (busy || _disposed) return;
    final generation = _begin();
    notifyListeners();
    await _finishRead(generation);
  }

  int _begin() {
    busy = true;
    return ++_generation;
  }

  Future<void> _finishRead(int generation) async {
    final statuses = await _facade.check(true);
    if (!_isCurrent(generation)) return;
    permission =
        statuses[PermissionKind.notifications] ?? PermissionState.unknown;
    busy = false;
    notifyListeners();
    if (_refreshPending && !_disposed) {
      _refreshPending = false;
      await _readStatus();
    }
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
