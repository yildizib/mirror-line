import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/service/call_history_service.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/pagination/grouped_paginated_notifier.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

class CallPresentation {
  const CallPresentation({
    required this.id,
    required this.direction,
    required this.number,
    required this.contactName,
    required this.timestamp,
    required this.status,
  });
  factory CallPresentation.fromRecord(CallHistoryRecord call) =>
      CallPresentation(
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

/// All calls from the same number (or the same unknown-number placeholder
/// when no number was resolved), grouped so the calls list can show one
/// row per caller instead of one row per call -- with a count and the most
/// recent timestamp, like a normal phone app's recents tab.
class CallGroup {
  /// The grouping key: contact name if known, else the raw number, else ''
  /// for unresolved calls (see [CallPresentation.groupKey]). All calls in this
  /// group share this identity.
  final String key;

  /// Display name (contact name if resolved, else number, else placeholder),
  /// already localized at group-build time.
  final String displayName;

  /// Every call in this group, newest first.
  final List<CallPresentation> calls;

  CallGroup({
    required this.key,
    required this.displayName,
    required this.calls,
  });

  CallPresentation get lastCall => calls.first;

  int get count => calls.length;

  /// The currently ringing call, if any. The UI uses the same event both to
  /// decide whether Reject is available and to target that action.
  CallPresentation? get activeCall =>
      calls.where((c) => c.status == 'ringing').firstOrNull;

  bool get hasActive => activeCall != null;

  /// Aggregated status label for the group row: if any call is still
  /// ringing, that; otherwise the most recent call's status.
  String statusLabel(AppLocalizations l) {
    if (hasActive) return l.callStatusRinging;
    return lastCall.statusLabel(l);
  }
}

/// Derives call groups from call history's flat list, grouped by
/// identity (contact name -> number -> unknown). Sorted with the most
/// recently active group first.
final callGroupsProvider = Provider<List<CallGroup>>((ref) {
  final calls = ref
      .watch(callHistoryRecordsProvider)
      .map(CallPresentation.fromRecord);
  final l = appL10n(ref);
  final byKey = <String, List<CallPresentation>>{};

  for (final call in calls) {
    (byKey[call.groupKey] ??= []).add(call);
  }

  final groups = byKey.entries.map((entry) {
    final sorted = entry.value.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return CallGroup(
      key: entry.key,
      displayName: sorted.first.displayName(l),
      calls: sorted,
    );
  }).toList();

  groups.sort((a, b) => b.lastCall.timestamp.compareTo(a.lastCall.timestamp));
  return groups;
});

/// Paginated version of [callGroupsProvider].
/// Loads today+yesterday first (capped at 25 groups), then older
/// groups on [CallGroupPaginated.loadMore].
final callGroupsPaginatedProvider =
    StateNotifierProvider<CallGroupPaginated, PaginatedListState<CallGroup>>((
      ref,
    ) {
      ref.watch(callHistoryResetProvider);
      final notifier = CallGroupPaginated(ref);
      Future.microtask(() => notifier.loadInitial());
      ref.listen(callHistoryRecordsProvider, (_, _) {
        Future.microtask(() => notifier.refresh());
      });
      return notifier;
    });

class CallGroupPaginated
    extends GroupedPaginatedNotifier<CallPresentation, CallGroup> {
  CallGroupPaginated(super.ref);

  @override
  Future<List<CallPresentation>> fetchRecent({required int limit}) async {
    final service = ref.read(callHistoryServiceProvider);
    return (await service.recent(
      limit: limit,
      since: yesterdayStart(),
    )).map(CallPresentation.fromRecord).toList();
  }

  @override
  Future<List<CallPresentation>> fetchOlder({
    required int limit,
    required int offset,
  }) async {
    final service = ref.read(callHistoryServiceProvider);
    return (await service.older(
      limit: limit,
      offset: offset,
      before: yesterdayStart(),
    )).map(CallPresentation.fromRecord).toList();
  }

  @override
  String groupKeyOf(CallPresentation event) => event.groupKey;

  @override
  String groupKeyOfGroup(CallGroup group) => group.key;

  @override
  List<CallPresentation> eventsOfGroup(CallGroup group) => group.calls;

  @override
  bool isRecentEvent(CallPresentation event) =>
      !event.timestamp.isBefore(yesterdayStart());

  @override
  CallGroup buildGroup(String key, List<CallPresentation> events) {
    final l = appL10n(ref);
    final sorted = events.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return CallGroup(
      key: key,
      displayName: sorted.first.displayName(l),
      calls: sorted,
    );
  }

  @override
  DateTime groupTimestamp(CallGroup group) => group.lastCall.timestamp;

  @override
  List<CallGroup> mergeGroups(
    List<CallGroup> existing,
    List<CallGroup> newGroups,
  ) {
    final freshIds = newGroups
        .expand((group) => group.calls)
        .map((call) => call.id)
        .toSet();
    final map = <String, CallGroup>{};
    for (final g in existing) {
      final retained = g.calls
          .where((call) => !freshIds.contains(call.id))
          .toList();
      if (retained.isNotEmpty) {
        map[g.key] = CallGroup(
          key: g.key,
          displayName: g.displayName,
          calls: retained,
        );
      }
    }
    for (final g in newGroups) {
      final prev = map[g.key];
      if (prev != null) {
        final merged = dedupeById([...g.calls, ...prev.calls], (c) => c.id)
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
        map[g.key] = CallGroup(
          key: g.key,
          displayName: g.displayName,
          calls: merged,
        );
      } else {
        map[g.key] = g;
      }
    }
    final result = map.values.toList()
      ..sort((a, b) => b.lastCall.timestamp.compareTo(a.lastCall.timestamp));
    return result;
  }
}
