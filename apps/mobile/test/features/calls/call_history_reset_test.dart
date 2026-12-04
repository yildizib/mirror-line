import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/calls/service/call_history_service.dart';
import 'package:mirrorline/features/calls/ui_service/call_group_provider.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';

class _DelayedCalls extends CallHistoryService {
  _DelayedCalls(super.ref);
  final first = Completer<List<CallHistoryRecord>>();
  int count = 0;

  @override
  Future<List<CallHistoryRecord>> recent({
    required int limit,
    DateTime? since,
  }) {
    if (count++ == 0) return first.future;
    return Future.value([
      CallHistoryRecord(
        id: 'new',
        direction: 'incoming',
        number: '+2',
        contactName: 'New',
        timestamp: DateTime.now(),
        status: 'missed',
      ),
    ]);
  }
}

void main() {
  test('history reset fences a delayed old group result', () async {
    late _DelayedCalls service;
    final container = ProviderContainer(
      overrides: [
        callHistoryServiceProvider.overrideWith(
          (ref) => service = _DelayedCalls(ref),
        ),
        callHistoryRecordsProvider.overrideWith((ref) => []),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      callGroupsPaginatedProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    await Future<void>.delayed(Duration.zero);
    final old = container.read(callGroupsPaginatedProvider.notifier);
    container.read(historyChangeSignalProvider.notifier).state++;
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(callGroupsPaginatedProvider.notifier),
      isNot(same(old)),
    );
    expect(
      container.read(callGroupsPaginatedProvider).items.single.lastCall.id,
      'new',
    );
    final now = DateTime.now();
    service.first.complete([
      _record(
        CallEvent(
          id: 'stale',
          direction: 'incoming',
          number: '+1',
          timestamp: now,
          encrypted: '',
          status: 'missed',
          createdAt: now,
        ),
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(callGroupsPaginatedProvider).items.single.lastCall.id,
      'new',
    );
  });
}

CallHistoryRecord _record(CallEvent call) => CallHistoryRecord(
  id: call.id,
  direction: call.direction,
  number: call.number,
  contactName: call.contactName,
  timestamp: call.timestamp,
  status: call.status,
);
