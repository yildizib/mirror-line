import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/notifications/service/foreground_notification_check_service.dart';

final foregroundNotificationCheckControllerProvider =
    ChangeNotifierProvider.autoDispose<ForegroundNotificationCheckController>(
      (ref) => ForegroundNotificationCheckController(ref),
    );

class ForegroundNotificationCheckController extends ChangeNotifier {
  ForegroundNotificationCheckController(this._ref);
  final Ref _ref;
  bool busy = false;
  bool failed = false;
  int? received;
  bool hasMore = false;
  int _generation = 0;
  bool _foreground = true;
  bool _disposed = false;

  void setForeground(bool value, {bool notify = true}) {
    _foreground = value;
    if (!value) {
      _generation++;
      busy = false;
      if (notify && !_disposed) notifyListeners();
    }
  }

  Future<void> check() async {
    if (_disposed || busy || !_foreground) return;
    final generation = ++_generation;
    busy = true;
    failed = false;
    received = null;
    hasMore = false;
    notifyListeners();
    try {
      final result = await _ref
          .read(foregroundNotificationCheckServiceProvider)
          .receive(
            foregroundCurrent: () async =>
                !_disposed && generation == _generation && _foreground,
          );
      if (_disposed || generation != _generation || !_foreground) return;
      await _ref.read(foregroundNotificationCheckServiceProvider).reload();
      if (_disposed || generation != _generation || !_foreground) return;
      received = result.received;
      hasMore = result.hasMore;
    } catch (_) {
      if (!_disposed && generation == _generation && _foreground) {
        // A prior page may already have committed before a later failure.
        // Reload the scoped feed even though the check remains retryable.
        try {
          await _ref.read(foregroundNotificationCheckServiceProvider).reload();
        } catch (_) {
          // Keep the original failure visible if the local reload also fails.
        }
        if (!_disposed && generation == _generation && _foreground) {
          failed = true;
        }
      }
    } finally {
      if (!_disposed && generation == _generation) {
        busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
