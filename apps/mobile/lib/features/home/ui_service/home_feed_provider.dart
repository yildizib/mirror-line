import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/home/service/home_feed_service.dart';
import 'package:mirrorline/features/calls/service/call_history_service.dart';
import 'package:mirrorline/features/sms/service/sms_history_service.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

class HomeCallView {
  const HomeCallView({
    required this.id,
    required this.direction,
    required this.number,
    required this.contactName,
    required this.timestamp,
    required this.status,
  });
  factory HomeCallView.fromRecord(CallHistoryRecord call) => HomeCallView(
    id: call.id,
    direction: call.direction,
    number: call.number,
    contactName: call.contactName,
    timestamp: call.timestamp,
    status: call.status,
  );
  final String id, direction, number, contactName, status;
  final DateTime timestamp;
  String get groupKey => contactName.isNotEmpty ? contactName : number;
  String displayName(AppLocalizations l) => contactName.isNotEmpty
      ? contactName
      : number.isNotEmpty
      ? number
      : l.callUnknownNumber;
  String statusLabel(AppLocalizations l) => switch (status) {
    'ringing' => l.callStatusRinging,
    'answered' => l.callStatusAnswered,
    'missed' => l.callStatusMissed,
    'rejected' => l.callStatusRejected,
    'ended' => l.callStatusEnded,
    'failed' => l.callStatusFailed,
    _ => status,
  };
}

class HomeSmsView {
  const HomeSmsView({
    required this.id,
    required this.direction,
    required this.address,
    required this.contactName,
    required this.body,
    required this.timestamp,
  });
  factory HomeSmsView.fromRecord(SmsHistoryRecord sms) => HomeSmsView(
    id: sms.id,
    direction: sms.direction,
    address: sms.address,
    contactName: sms.contactName,
    body: sms.body,
    timestamp: sms.timestamp,
  );
  final String id, direction, address, contactName, body;
  final DateTime timestamp;
  String displayName(AppLocalizations l) => contactName.isNotEmpty
      ? contactName
      : address.isNotEmpty
      ? address
      : l.smsUnknownSender;
}

class HomeNotificationView {
  const HomeNotificationView({
    required this.id,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.timestamp,
  });
  factory HomeNotificationView.fromRecord(
    HomeNotificationRecord notification,
  ) => HomeNotificationView(
    id: notification.id,
    packageName: notification.packageName,
    appName: notification.appName,
    title: notification.title,
    text: notification.text,
    timestamp: notification.timestamp,
  );
  final String id, packageName, appName, title, text;
  final DateTime timestamp;
  String get displayName => appName.isNotEmpty ? appName : packageName;
}

final homeFeedSessionActionsProvider = Provider<HomeFeedSessionActions>(
  HomeFeedSessionActions.new,
);

class HomeFeedSessionActions {
  HomeFeedSessionActions(this._ref);
  final Ref _ref;
  void clear() {
    _ref.read(homeFeedServiceProvider).clearNotifications();
    _ref.invalidate(homeFeedPaginatedProvider);
  }

  void reset() {
    _ref.read(homeFeedServiceProvider).resetNotifications();
    _ref.invalidate(homeFeedPaginatedProvider);
  }
}

/// One entry in the unified Home Feed -- wraps a call, SMS or mirrored
/// notification event so the feed can merge and sort all three by
/// timestamp without caring which kind each one is.
sealed class HomeFeedItem {
  DateTime get timestamp;

  String get id;
}

class CallFeedItem extends HomeFeedItem {
  final HomeCallView event;

  CallFeedItem(this.event);

  @override
  DateTime get timestamp => event.timestamp;

  @override
  String get id => event.id;
}

class SmsFeedItem extends HomeFeedItem {
  final HomeSmsView message;

  SmsFeedItem(this.message);

  @override
  DateTime get timestamp => message.timestamp;

  @override
  String get id => message.id;
}

class NotificationFeedItem extends HomeFeedItem {
  final HomeNotificationView event;

  NotificationFeedItem(this.event);

  @override
  DateTime get timestamp => event.timestamp;

  @override
  String get id => event.id;
}

/// Merges the three service-provided event streams
/// into one chronological stream, newest first. Read-only by design (see
/// HomeFeedScreen) -- this is a flat view for browsing, not a place to
/// mutate any of the three underlying lists.
final homeFeedProvider = Provider<List<HomeFeedItem>>((ref) {
  final calls = ref.watch(homeFeedCallsProvider).map(HomeCallView.fromRecord);
  final sms = ref.watch(homeFeedSmsProvider).map(HomeSmsView.fromRecord);
  final notifications = ref
      .watch(homeFeedNotificationsProvider)
      .map(HomeNotificationView.fromRecord);

  final items = <HomeFeedItem>[
    ...calls.map(CallFeedItem.new),
    ...sms.map(SmsFeedItem.new),
    ...notifications.map(NotificationFeedItem.new),
  ];
  items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return items;
});

/// Paginated home feed: fetches 25 from each source in parallel,
/// merges by timestamp DESC, truncates to 25. loadMore advances
/// all 3 offsets and re-merges.
enum HomeFeedFilter { all, calls, sms, apps }

final homeFeedFilterProvider = StateProvider<HomeFeedFilter>(
  (ref) => HomeFeedFilter.all,
);

final homeFeedPaginatedProvider =
    StateNotifierProvider<HomeFeedPaginated, PaginatedListState<HomeFeedItem>>((
      ref,
    ) {
      ref.watch(homeFeedHistoryResetProvider);
      final notifier = HomeFeedPaginated(
        ref,
        ref.watch(homeFeedFilterProvider),
      );
      Future.microtask(() => notifier.loadInitial());
      ref.listen(homeFeedCallsProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      ref.listen(homeFeedSmsProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      ref.listen(homeFeedNotificationsProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      return notifier;
    });

enum _FeedOperation { initial, more, refresh }

class HomeFeedPaginated
    extends StateNotifier<PaginatedListState<HomeFeedItem>> {
  HomeFeedPaginated(this.ref, [this.filter = HomeFeedFilter.all])
    : super(PaginatedListState<HomeFeedItem>());
  final Ref ref;
  final HomeFeedFilter filter;
  _FeedCursor _cursor = _FeedCursor();
  _FeedOperation? _failedOperation;
  bool _refreshPending = false;

  Future<void> loadInitial() => _run(_FeedOperation.initial);
  Future<void> loadMore() => _run(_FeedOperation.more);
  Future<void> refresh() => _run(_FeedOperation.refresh);
  Future<void> retry() => _run(_failedOperation ?? _FeedOperation.initial);

  Future<void> _run(_FeedOperation operation) async {
    if (!mounted) return;
    if (state.isLoading) {
      if (operation == _FeedOperation.refresh) _refreshPending = true;
      return;
    }
    if (operation == _FeedOperation.more && state.hasReachedEnd) return;
    state = state.copyWith(isLoading: true, hasError: false);
    try {
      final cursor = operation == _FeedOperation.more
          ? _cursor.copy()
          : _FeedCursor();
      final target = operation == _FeedOperation.more
          ? kDefaultPageSize
          : operation == _FeedOperation.refresh && state.items.isNotEmpty
          ? state.items.length
          : kDefaultPageSize;
      final page = await _take(cursor, target);
      if (!mounted) return;
      final items = operation == _FeedOperation.more
          ? [...state.items, ...page]
          : page;
      _cursor = cursor;
      _failedOperation = null;
      state = PaginatedListState<HomeFeedItem>(
        items: items,
        hasLoadedInitial: true,
        hasReachedEnd: cursor.finished,
      );
    } catch (_) {
      if (!mounted) return;
      _failedOperation = operation;
      state = state.copyWith(isLoading: false, hasError: true);
    }
    if (mounted && _refreshPending) {
      _refreshPending = false;
      await refresh();
    }
  }

  Future<List<HomeFeedItem>> _take(_FeedCursor cursor, int count) async {
    final result = <HomeFeedItem>[];
    while (result.length < count) {
      for (var source = 0; source < 3; source++) {
        if (filter != HomeFeedFilter.all && source != filter.index - 1) {
          cursor.exhausted[source] = true;
          continue;
        }
        if (cursor.buffers[source].isNotEmpty || cursor.exhausted[source]) {
          continue;
        }
        final offset = cursor.offsets[source];
        final List<HomeFeedItem> batch;
        switch (source) {
          case 0:
            batch =
                (await ref
                        .read(homeFeedServiceProvider)
                        .calls(limit: kDefaultPageSize, offset: offset))
                    .map(HomeCallView.fromRecord)
                    .map(CallFeedItem.new)
                    .toList();
          case 1:
            batch =
                (await ref
                        .read(homeFeedServiceProvider)
                        .sms(limit: kDefaultPageSize, offset: offset))
                    .map(HomeSmsView.fromRecord)
                    .map(SmsFeedItem.new)
                    .toList();
          default:
            batch =
                (await ref
                        .read(homeFeedServiceProvider)
                        .notifications(limit: kDefaultPageSize, offset: offset))
                    .map(HomeNotificationView.fromRecord)
                    .map(NotificationFeedItem.new)
                    .toList();
        }
        cursor.offsets[source] += batch.length;
        cursor.exhausted[source] = batch.length < kDefaultPageSize;
        cursor.buffers[source].addAll(batch);
      }
      var selected = -1;
      for (var source = 0; source < 3; source++) {
        if (cursor.buffers[source].isEmpty) continue;
        if (selected == -1 ||
            _compare(
                  cursor.buffers[source].first,
                  cursor.buffers[selected].first,
                ) <
                0) {
          selected = source;
        }
      }
      if (selected == -1) break;
      result.add(cursor.buffers[selected].removeAt(0));
    }
    return result;
  }

  int _compare(HomeFeedItem a, HomeFeedItem b) {
    final time = b.timestamp.compareTo(a.timestamp);
    if (time != 0) return time;
    final kind = _kind(a).compareTo(_kind(b));
    return kind != 0 ? kind : b.id.compareTo(a.id);
  }

  int _kind(HomeFeedItem item) => switch (item) {
    CallFeedItem() => 0,
    SmsFeedItem() => 1,
    NotificationFeedItem() => 2,
  };
}

class _FeedCursor {
  _FeedCursor()
    : offsets = [0, 0, 0],
      exhausted = [false, false, false],
      buffers = List.generate(3, (_) => <HomeFeedItem>[]);
  _FeedCursor._(this.offsets, this.exhausted, this.buffers);
  final List<int> offsets;
  final List<bool> exhausted;
  final List<List<HomeFeedItem>> buffers;
  _FeedCursor copy() => _FeedCursor._(
    List.of(offsets),
    List.of(exhausted),
    buffers.map((buffer) => List<HomeFeedItem>.of(buffer)).toList(),
  );
  bool get finished =>
      exhausted.every((value) => value) && buffers.every((b) => b.isEmpty);
}
