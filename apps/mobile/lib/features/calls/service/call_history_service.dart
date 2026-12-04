import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';

/// Only the fields needed to render and act on a legacy call.
class CallHistoryRecord {
  const CallHistoryRecord({
    required this.id,
    required this.direction,
    required this.number,
    required this.contactName,
    required this.timestamp,
    required this.status,
  });

  final String id, direction, number, contactName, status;
  final DateTime timestamp;
}

CallHistoryRecord _historyRecord(CallEvent call) => CallHistoryRecord(
  id: call.id,
  direction: call.direction,
  number: call.number,
  contactName: call.contactName,
  timestamp: call.timestamp,
  status: call.status,
);

final callHistoryServiceProvider = Provider<CallHistoryService>(
  CallHistoryService.new,
);
final callHistoryRecordsProvider = Provider<List<CallHistoryRecord>>(
  (ref) => ref.watch(callFacadeProvider).map(_historyRecord).toList(),
);
final callHistoryResetProvider = Provider<int>(
  (ref) => ref.watch(historyChangeSignalProvider),
);

class CallHistoryService {
  CallHistoryService(this._ref);
  final Ref _ref;

  Future<List<CallHistoryRecord>> recent({
    required int limit,
    DateTime? since,
  }) async =>
      (await _ref
              .read(callFacadeProvider.notifier)
              .loadRecent(limit: limit, since: since))
          .map(_historyRecord)
          .toList();

  Future<List<CallHistoryRecord>> older({
    required int limit,
    required int offset,
    DateTime? before,
  }) async =>
      (await _ref
              .read(callFacadeProvider.notifier)
              .loadOlder(limit: limit, offset: offset, before: before))
          .map(_historyRecord)
          .toList();
}
