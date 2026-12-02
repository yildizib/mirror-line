import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/notification_consent_lease.dart';

/// In-memory consent for exactly one foreground relay session.
final foregroundNotificationConsentProvider =
    ChangeNotifierProvider<ForegroundNotificationConsentController>(
      (ref) => ForegroundNotificationConsentController(),
    );

class ForegroundNotificationConsentController extends ChangeNotifier
    implements NotificationConsentLease {
  String? _packageName;
  String? _userId;
  String? _deviceId;
  String? _peerId;
  Future<bool> Function()? _sessionCurrent;
  int _generation = 0;
  bool _disposed = false;
  bool _notQueued = false;
  bool _hasHeld = false;
  bool _inspectionFailed = false;

  @override
  int get generation => _generation;
  bool get active => _packageName != null;
  bool get failed => _notQueued || _hasHeld || _inspectionFailed;
  bool get notQueued => _notQueued;
  bool get hasHeld => _hasHeld;
  bool get inspectionFailed => _inspectionFailed;
  String? get selectedPackage => _packageName;

  /// Call only after the user selected one app and explicitly pressed Start,
  /// and after the coordinator validated the authenticated, compared peer.
  void start({
    required String packageName,
    required String userId,
    required String deviceId,
    required String peerId,
    required Future<bool> Function() sessionCurrent,
  }) {
    if (_disposed ||
        [packageName, userId, deviceId, peerId].any((v) => v.isEmpty)) {
      return;
    }
    _generation++;
    _notQueued = false;
    _hasHeld = false;
    _inspectionFailed = false;
    _packageName = packageName;
    _userId = userId;
    _deviceId = deviceId;
    _peerId = peerId;
    _sessionCurrent = sessionCurrent;
    notifyListeners();
  }

  @override
  Future<bool> consentCurrent({
    required String packageName,
    required String userId,
    required String deviceId,
    required String peerId,
    int? leaseGeneration,
  }) async {
    final generation = _generation;
    if (leaseGeneration != null && leaseGeneration != generation) return false;
    if (_disposed ||
        _packageName != packageName ||
        _userId != userId ||
        _deviceId != deviceId ||
        _peerId != peerId ||
        _sessionCurrent == null) {
      return false;
    }
    try {
      final current = await _sessionCurrent!();
      return current &&
          !_disposed &&
          generation == _generation &&
          _packageName == packageName &&
          _userId == userId &&
          _deviceId == deviceId &&
          _peerId == peerId;
    } catch (_) {
      return false;
    }
  }

  void reportNotQueued() {
    if (_disposed || !active) return;
    _notQueued = true;
    notifyListeners();
  }

  void setHeld(bool value) {
    if (_disposed || !active || (_hasHeld == value && !_inspectionFailed)) {
      return;
    }
    _hasHeld = value;
    _inspectionFailed = false;
    notifyListeners();
  }

  void reportInspectionFailure() {
    if (_disposed || !active) return;
    _hasHeld = false;
    _inspectionFailed = true;
    notifyListeners();
  }

  @override
  void stop({bool notify = true}) {
    _generation++;
    final wasActive = active;
    _packageName = _userId = _deviceId = _peerId = null;
    _sessionCurrent = null;
    _notQueued = false;
    _hasHeld = false;
    _inspectionFailed = false;
    if (notify && wasActive && !_disposed) notifyListeners();
  }

  @override
  void dispose() {
    stop(notify: false);
    _disposed = true;
    super.dispose();
  }
}
