import 'dart:async';

import 'package:logger/logger.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';

/// Keeps local replay tombstones for their contracted eight-day window.
class ReplayRetentionFacade {
  ReplayRetentionFacade({
    required this._dao,
    this._interval = const Duration(hours: 1),
  });

  final SyncPersistenceDao _dao;
  final Duration _interval;
  Timer? _timer;
  bool _running = false;

  void start() {
    if (_timer != null) return;
    unawaited(sweep());
    _timer = Timer.periodic(_interval, (_) => unawaited(sweep()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> sweep() async {
    if (_running) return;
    _running = true;
    try {
      await _dao.cleanupReplay();
    } catch (_) {
      Logger().w('Replay retention failed; will retry.');
    } finally {
      _running = false;
    }
  }
}
