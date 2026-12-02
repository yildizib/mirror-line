import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';

final foregroundNotificationCheckServiceProvider =
    Provider<ForegroundNotificationCheckService>(
      ForegroundNotificationCheckService.new,
    );

/// Coordinates the foreground relay and scoped feed without exposing facades
/// to presentation orchestration.
class ForegroundNotificationCheckService {
  ForegroundNotificationCheckService(this._ref);
  final Ref _ref;

  Future<({int received, bool hasMore})> receive({
    required Future<bool> Function() foregroundCurrent,
  }) async {
    final coordinator = await _ref.read(
      notificationRelayCoordinatorProvider.future,
    );
    if (coordinator == null || !await foregroundCurrent()) {
      throw StateError('unavailable');
    }
    final result = await coordinator.receive(
      foregroundCurrent: foregroundCurrent,
    );
    return (received: result.received, hasMore: result.hasMore);
  }

  Future<void> reload() =>
      _ref.read(notificationFacadeProvider.notifier).load();
}
