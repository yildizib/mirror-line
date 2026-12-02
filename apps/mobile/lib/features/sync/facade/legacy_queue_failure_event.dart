import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A queued product operation reached its terminal retry limit.
enum LegacyQueueFailureKind { sms, call }

class LegacyQueueFailureEvent {
  const LegacyQueueFailureEvent({required this.kind, required this.entryId});
  final LegacyQueueFailureKind kind;
  final String entryId;
}

typedef LegacyQueueFailureDispatcher =
    Future<void> Function(LegacyQueueFailureEvent event);

/// Missing production composition must not silently discard terminal failures.
final legacyQueueFailureDispatcherProvider =
    Provider<LegacyQueueFailureDispatcher>(
      (_) =>
          (_) async =>
              throw StateError('Legacy queue failure dispatcher unavailable'),
    );
