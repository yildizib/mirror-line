import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

export 'package:mirrorline/features/notifications/facade/notification_facade.dart'
    show notificationFacadeProvider;
export 'package:mirrorline/features/settings/facade/settings_gateways.dart';

/// One entry in the unified Home Feed -- wraps a call, SMS or mirrored
/// notification event so the feed can merge and sort all three by
/// timestamp without caring which kind each one is.
sealed class HomeFeedItem {
  DateTime get timestamp;

  String get id;
}

class CallFeedItem extends HomeFeedItem {
  final CallEvent event;

  CallFeedItem(this.event);

  @override
  DateTime get timestamp => event.timestamp;

  @override
  String get id => event.id;
}

class SmsFeedItem extends HomeFeedItem {
  final SmsMessage message;

  SmsFeedItem(this.message);

  @override
  DateTime get timestamp => message.timestamp;

  @override
  String get id => message.id;
}

class NotificationFeedItem extends HomeFeedItem {
  final NotificationEvent event;

  NotificationFeedItem(this.event);

  @override
  DateTime get timestamp => event.timestamp;

  @override
  String get id => event.id;
}

/// Merges callFacadeProvider + smsFacadeProvider + notificationFacadeProvider
/// into one chronological stream, newest first. Read-only by design (see
/// HomeFeedScreen) -- this is a flat view for browsing, not a place to
/// mutate any of the three underlying lists.
final homeFeedProvider = Provider<List<HomeFeedItem>>((ref) {
  final calls = ref.watch(callFacadeProvider);
  final sms = ref.watch(smsFacadeProvider);
  final notifications = ref.watch(notificationFacadeProvider);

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
      ref.watch(historyChangeSignalProvider);
      final notifier = HomeFeedPaginated(
        ref,
        ref.watch(homeFeedFilterProvider),
      );
      Future.microtask(() => notifier.loadInitial());
      ref.listen(callFacadeProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      ref.listen(smsFacadeProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      ref.listen(notificationFacadeProvider, (_, _) {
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
                        .read(callFacadeProvider.notifier)
                        .loadOlder(limit: kDefaultPageSize, offset: offset))
                    .map(CallFeedItem.new)
                    .toList();
          case 1:
            batch =
                (await ref
                        .read(smsFacadeProvider.notifier)
                        .loadOlder(limit: kDefaultPageSize, offset: offset))
                    .map(SmsFeedItem.new)
                    .toList();
          default:
            batch =
                (await ref
                        .read(notificationFacadeProvider.notifier)
                        .loadOlder(limit: kDefaultPageSize, offset: offset))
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
