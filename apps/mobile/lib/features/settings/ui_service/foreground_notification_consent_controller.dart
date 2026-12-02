import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/foreground_notification_consent_service.dart'
    as service;

final foregroundNotificationConsentProvider =
    ChangeNotifierProvider<ForegroundNotificationConsentController>((ref) {
      return ForegroundNotificationConsentController._(
        ref.read(service.foregroundNotificationConsentProvider),
      );
    });

/// UI-service view and actions for one foreground consent session.
class ForegroundNotificationConsentController extends ChangeNotifier {
  ForegroundNotificationConsentController()
    : _ownsInner = true,
      _inner = service.ForegroundNotificationConsentController() {
    _inner.addListener(_changed);
  }
  ForegroundNotificationConsentController._(this._inner) : _ownsInner = false {
    _inner.addListener(_changed);
  }
  final service.ForegroundNotificationConsentController _inner;
  final bool _ownsInner;
  void _changed() => notifyListeners();
  int get generation => _inner.generation;
  bool get active => _inner.active;
  bool get failed => _inner.failed;
  bool get notQueued => _inner.notQueued;
  bool get hasHeld => _inner.hasHeld;
  bool get inspectionFailed => _inner.inspectionFailed;
  String? get selectedPackage => _inner.selectedPackage;
  void start({
    required String packageName,
    required String userId,
    required String deviceId,
    required String peerId,
    required Future<bool> Function() sessionCurrent,
  }) => _inner.start(
    packageName: packageName,
    userId: userId,
    deviceId: deviceId,
    peerId: peerId,
    sessionCurrent: sessionCurrent,
  );
  Future<bool> consentCurrent({
    required String packageName,
    required String userId,
    required String deviceId,
    required String peerId,
    int? leaseGeneration,
  }) => _inner.consentCurrent(
    packageName: packageName,
    userId: userId,
    deviceId: deviceId,
    peerId: peerId,
    leaseGeneration: leaseGeneration,
  );
  void reportNotQueued() => _inner.reportNotQueued();
  void setHeld(bool value) => _inner.setHeld(value);
  void reportInspectionFailure() => _inner.reportInspectionFailure();
  void stop({bool notify = true}) => _inner.stop(notify: notify);
  @override
  void dispose() {
    _inner.removeListener(_changed);
    if (_ownsInner) _inner.dispose();
    super.dispose();
  }
}
