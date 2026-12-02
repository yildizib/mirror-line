import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/service/foreground_relay_controller_service.dart'
    as service;

final foregroundNotificationRelayControllerProvider =
    ChangeNotifierProvider.autoDispose<ForegroundNotificationRelayController>(
      (ref) => ForegroundNotificationRelayController._(
        ref.watch(service.foregroundRelayControllerServiceProvider.notifier),
      ),
    );

class ForegroundNotificationRelayController extends ChangeNotifier {
  ForegroundNotificationRelayController._(this._service) {
    _service.addListener(_changed);
  }
  final service.ForegroundRelayControllerService _service;
  void _changed() => notifyListeners();
  bool get active => _service.active;
  bool get failed => _service.failed;
  bool get notQueued => _service.notQueued;
  bool get hasHeld => _service.hasHeld;
  bool get heldUnknown => _service.heldUnknown;
  bool get busy => _service.busy;
  String? get selectedPackage => _service.selectedPackage;
  Future<bool> start(String packageName) => _service.start(packageName);
  Future<void> retry() => _service.retry();
  void stop({bool notify = true}) => _service.stop(notify: notify);
  @override
  void dispose() {
    _service.removeListener(_changed);
    _service.stop(notify: false);
    super.dispose();
  }
}
