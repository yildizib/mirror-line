import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/base/source_pause_store.dart';

final sourcePauseFacadeProvider = Provider<SourcePauseFacade>(
  (ref) => SourcePauseFacade(),
);

/// Serializes preference operations so a successful pause is visible to the
/// next forwarding decision. Failed reads propagate to callers to fail closed.
class SourcePauseFacade {
  SourcePauseFacade({SourcePauseStore? store, DateTime Function()? now})
    : _store = store ?? SourcePauseStore(),
      _now = now ?? DateTime.now;

  final SourcePauseStore _store;
  final DateTime Function() _now;
  Future<void> _tail = Future.value();

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<DateTime?> read() => _enqueue(() async {
    final value = await _store.read();
    if (value == null) return null;
    final deadline = DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    return deadline.isAfter(_now()) ? deadline : null;
  });

  /// Holds the same operation queue as [pause] and [resume] through the
  /// outgoing action. A pause cannot report success while an earlier new
  /// Source event is still being sent or queued.
  Future<bool> forwardIfActive(Future<bool> Function() action) =>
      _enqueue(() async {
        try {
          final value = await _store.read();
          if (value != null &&
              DateTime.fromMillisecondsSinceEpoch(
                value,
                isUtc: true,
              ).isAfter(_now())) {
            return false;
          }
        } catch (_) {
          return false;
        }
        return action();
      });

  Future<bool> pause(Duration duration) => _enqueue(() async {
    if (![15, 30, 60].contains(duration.inMinutes) ||
        duration != Duration(minutes: duration.inMinutes)) {
      return false;
    }
    try {
      await _store.write(_now().add(duration).millisecondsSinceEpoch);
      return true;
    } catch (_) {
      return false;
    }
  });

  Future<bool> resume() => _enqueue(() async {
    try {
      await _store.write(null);
      return true;
    } catch (_) {
      return false;
    }
  });
}
