import 'dart:async';

/// Foreground periodic checks supplement the mandatory reconnect/resume check.
/// The server remains authoritative for activation while this device is asleep.
class KeyLifecycleSchedule {
  Timer? _timer;

  void start(Future<void> Function() check) {
    stop();
    _timer = Timer.periodic(
      const Duration(hours: 1),
      (_) => unawaited(check()),
    );
    unawaited(check());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
