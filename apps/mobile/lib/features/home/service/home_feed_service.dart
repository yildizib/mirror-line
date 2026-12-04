import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/service/call_history_service.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sms/service/sms_history_service.dart';

/// Only notification fields required by the Home feed.
class HomeNotificationRecord {
  const HomeNotificationRecord({
    required this.id,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.timestamp,
  });
  final String id, packageName, appName, title, text;
  final DateTime timestamp;
}

HomeNotificationRecord _notificationRecord(NotificationEvent event) =>
    HomeNotificationRecord(
      id: event.id,
      packageName: event.packageName,
      appName: event.appName,
      title: event.title,
      text: event.text,
      timestamp: event.timestamp,
    );

final homeFeedServiceProvider = Provider<HomeFeedService>(HomeFeedService.new);
final homeFeedCallsProvider = Provider<List<CallHistoryRecord>>(
  (ref) => ref.watch(callHistoryRecordsProvider),
);
final homeFeedSmsProvider = Provider<List<SmsHistoryRecord>>(
  (ref) => ref.watch(smsHistoryRecordsProvider),
);
final homeFeedNotificationsProvider = Provider<List<HomeNotificationRecord>>(
  (ref) =>
      ref.watch(notificationFacadeProvider).map(_notificationRecord).toList(),
);
final homeFeedHistoryResetProvider = Provider<int>(
  (ref) => ref.watch(callHistoryResetProvider),
);

class HomeFeedService {
  HomeFeedService(this._ref);
  final Ref _ref;

  Future<List<CallHistoryRecord>> calls({
    required int limit,
    required int offset,
  }) =>
      _ref.read(callHistoryServiceProvider).older(limit: limit, offset: offset);
  Future<List<SmsHistoryRecord>> sms({
    required int limit,
    required int offset,
  }) =>
      _ref.read(smsHistoryServiceProvider).older(limit: limit, offset: offset);
  Future<List<HomeNotificationRecord>> notifications({
    required int limit,
    required int offset,
  }) async =>
      (await _ref
              .read(notificationFacadeProvider.notifier)
              .loadOlder(limit: limit, offset: offset))
          .map(_notificationRecord)
          .toList();

  /// Clear the active session view before teardown.
  void clearNotifications() =>
      _ref.read(notificationFacadeProvider.notifier).clearSessionView();

  /// Reset cached notifications before opening a new authenticated Home.
  void resetNotifications() => _ref.invalidate(notificationFacadeProvider);
}
