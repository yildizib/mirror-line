import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sms/service/sms_history_service.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/shared/pagination/grouped_paginated_notifier.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

class SmsPresentationMessage {
  const SmsPresentationMessage({
    required this.id,
    required this.threadId,
    required this.address,
    required this.contactName,
    required this.body,
    required this.direction,
    required this.status,
    required this.timestamp,
  });
  factory SmsPresentationMessage.fromRecord(SmsHistoryRecord record) =>
      SmsPresentationMessage(
        id: record.id,
        threadId: record.threadId,
        address: record.address,
        contactName: record.contactName,
        body: record.body,
        direction: record.direction,
        status: record.status,
        timestamp: record.timestamp,
      );
  final String id, threadId, address, contactName, body, direction, status;
  final DateTime timestamp;
}

final smsHistoryActionsProvider = Provider<SmsHistoryActions>(
  SmsHistoryActions.new,
);

class SmsHistoryActions {
  SmsHistoryActions(this.ref);
  final Ref ref;
  Future<void> removeThreads(Iterable<String> addresses) async {
    final service = ref.read(smsHistoryServiceProvider);
    for (final address in addresses) {
      await service.removeThread(address);
    }
  }
}

/// Every message exchanged with a single address, grouped so the SMS
/// screen can read as a normal conversation list instead of one flat,
/// unordered timeline of every incoming and outgoing message.
class SmsThread {
  final String address;
  final String contactName;
  final List<SmsPresentationMessage> messages; // chronological, oldest first

  /// Display name (contact name if resolved, else address, else
  /// placeholder), already localized at thread-build time.
  final String displayName;

  SmsThread({
    required this.address,
    required this.contactName,
    required this.messages,
    required this.displayName,
  });

  SmsPresentationMessage get lastMessage => messages.last;
}

/// Derives conversations from SMS history's flat list, grouped by
/// address -- native never supplies a real Android thread id (see
/// MirrorLineService, which always sends threadId ""), so address is the
/// only key that reliably ties a reply to the message it answers. Sorted
/// most-recently-active conversation first.
final smsThreadsProvider = Provider<List<SmsThread>>((ref) {
  final messages = ref
      .watch(smsHistoryRecordsProvider)
      .map(SmsPresentationMessage.fromRecord);
  final l = appL10n(ref);
  final byAddress = <String, List<SmsPresentationMessage>>{};
  for (final m in messages) {
    (byAddress[m.address] ??= []).add(m);
  }

  final threads = byAddress.entries.map((entry) {
    final sorted = entry.value.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final contactName = sorted.reversed
        .map((m) => m.contactName)
        .firstWhere((name) => name.isNotEmpty, orElse: () => '');
    return SmsThread(
      address: entry.key,
      contactName: contactName,
      messages: sorted,
      displayName: contactName.isNotEmpty
          ? contactName
          : (entry.key.isNotEmpty ? entry.key : l.smsUnknownSender),
    );
  }).toList();

  threads.sort(
    (a, b) => b.lastMessage.timestamp.compareTo(a.lastMessage.timestamp),
  );
  return threads;
});

/// Paginated SMS thread list (today+yesterday default, 25 threads per page).
final smsThreadsPaginatedProvider =
    StateNotifierProvider<SmsThreadPaginated, PaginatedListState<SmsThread>>((
      ref,
    ) {
      ref.watch(smsHistoryResetProvider);
      final notifier = SmsThreadPaginated(ref);
      Future.microtask(() => notifier.loadInitial());
      ref.listen(smsHistoryRecordsProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      return notifier;
    });

class SmsThreadPaginated
    extends GroupedPaginatedNotifier<SmsPresentationMessage, SmsThread> {
  SmsThreadPaginated(super.ref);

  @override
  Future<List<SmsPresentationMessage>> fetchRecent({required int limit}) async {
    final service = ref.read(smsHistoryServiceProvider);
    return (await service.recent(
      limit: limit,
      since: yesterdayStart(),
    )).map(SmsPresentationMessage.fromRecord).toList();
  }

  @override
  Future<List<SmsPresentationMessage>> fetchOlder({
    required int limit,
    required int offset,
  }) async {
    final service = ref.read(smsHistoryServiceProvider);
    return (await service.older(
      limit: limit,
      offset: offset,
      before: yesterdayStart(),
    )).map(SmsPresentationMessage.fromRecord).toList();
  }

  @override
  String groupKeyOf(SmsPresentationMessage msg) => msg.address;

  @override
  String groupKeyOfGroup(SmsThread group) => group.address;

  @override
  List<SmsPresentationMessage> eventsOfGroup(SmsThread group) => group.messages;

  @override
  bool isRecentEvent(SmsPresentationMessage event) =>
      !event.timestamp.isBefore(yesterdayStart());

  @override
  SmsThread buildGroup(String key, List<SmsPresentationMessage> events) {
    final l = appL10n(ref);
    final sorted = events.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final contactName = sorted.reversed
        .map((m) => m.contactName)
        .firstWhere((name) => name.isNotEmpty, orElse: () => '');
    return SmsThread(
      address: key,
      contactName: contactName,
      messages: sorted,
      displayName: contactName.isNotEmpty
          ? contactName
          : (key.isNotEmpty ? key : l.smsUnknownSender),
    );
  }

  @override
  DateTime groupTimestamp(SmsThread group) => group.lastMessage.timestamp;

  @override
  List<SmsThread> mergeGroups(
    List<SmsThread> existing,
    List<SmsThread> newGroups,
  ) {
    final freshIds = newGroups
        .expand((group) => group.messages)
        .map((message) => message.id)
        .toSet();
    final map = <String, SmsThread>{};
    for (final g in existing) {
      final retained = g.messages
          .where((message) => !freshIds.contains(message.id))
          .toList();
      if (retained.isNotEmpty) {
        map[g.address] = SmsThread(
          address: g.address,
          contactName: g.contactName,
          messages: retained,
          displayName: g.displayName,
        );
      }
    }
    for (final g in newGroups) {
      final prev = map[g.address];
      if (prev != null) {
        final merged = dedupeById([
          ...g.messages,
          ...prev.messages,
        ], (m) => m.id)..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        map[g.address] = SmsThread(
          address: g.address,
          contactName: g.contactName,
          messages: merged,
          displayName: g.displayName,
        );
      } else {
        map[g.address] = g;
      }
    }
    final result = map.values.toList()
      ..sort(
        (a, b) => b.lastMessage.timestamp.compareTo(a.lastMessage.timestamp),
      );
    return result;
  }
}

/// Paginated SMS thread detail (single conversation).
/// Loads newest 25 messages first (sorted ASC), then older messages
/// on [SmsThreadDetailPaginated.loadOlder] via upward scroll.
final smsThreadDetailPaginatedProvider =
    StateNotifierProvider.family<
      SmsThreadDetailPaginated,
      PaginatedListState<SmsPresentationMessage>,
      String
    >((ref, address) {
      ref.watch(smsHistoryResetProvider);
      final notifier = SmsThreadDetailPaginated(ref, address);
      Future.microtask(() => notifier.loadInitial());
      ref.listen(smsHistoryRecordsProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      return notifier;
    });

class SmsThreadDetailPaginated
    extends StateNotifier<PaginatedListState<SmsPresentationMessage>> {
  SmsThreadDetailPaginated(this.ref, this.address)
    : super(PaginatedListState<SmsPresentationMessage>());

  final Ref ref;
  final String address;

  Future<void> loadInitial() async {
    if (!mounted || state.isLoading) return;
    state = state.copyWith(isLoading: true);
    try {
      final service = ref.read(smsHistoryServiceProvider);
      final all = (await service.recentByAddress(
        address: address,
        limit: kDefaultPageSize,
      )).map(SmsPresentationMessage.fromRecord).toList();
      if (!mounted) return;
      state = PaginatedListState<SmsPresentationMessage>(
        items: all,
        isLoading: false,
        hasLoadedInitial: true,
        hasReachedEnd: all.length < kDefaultPageSize,
        pageOffset: all.length,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<void> loadOlder() async {
    if (!mounted || state.isLoading || state.hasReachedEnd) return;
    state = state.copyWith(isLoading: true);
    try {
      final service = ref.read(smsHistoryServiceProvider);
      final older = (await service.olderByAddress(
        address: address,
        limit: kDefaultPageSize,
        offset: state.pageOffset,
      )).map(SmsPresentationMessage.fromRecord).toList();
      if (!mounted) return;
      final merged = [...older, ...state.items];
      state = PaginatedListState<SmsPresentationMessage>(
        items: merged,
        isLoading: false,
        hasLoadedInitial: state.hasLoadedInitial,
        hasReachedEnd: older.length < kDefaultPageSize,
        pageOffset: state.pageOffset + older.length,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  /// Re-fetches the newest messages for this thread and merges any new
  /// incoming/reply messages into the already-loaded list (deduped by id),
  /// preserving the oldest-first ascending order.
  Future<void> refresh() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    try {
      final service = ref.read(smsHistoryServiceProvider);
      final fresh = (await service.recentByAddress(
        address: address,
        limit: kDefaultPageSize,
      )).map(SmsPresentationMessage.fromRecord).toList();
      if (!mounted) return;
      final merged = dedupeById([...fresh, ...state.items], (m) => m.id)
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      state = PaginatedListState<SmsPresentationMessage>(
        items: merged,
        isLoading: false,
        hasLoadedInitial: true,
        hasReachedEnd: state.hasReachedEnd,
        pageOffset: state.pageOffset,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }
}
