import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/service/sms_history_service.dart';
import 'package:mirrorline/features/sms/ui_service/sms_thread_provider.dart';

class _DelayedHistory extends SmsHistoryService {
  _DelayedHistory(super.ref);
  final first = Completer<List<SmsHistoryRecord>>();
  int reads = 0;

  @override
  Future<List<SmsHistoryRecord>> recentByAddress({
    required String address,
    required int limit,
  }) {
    if (reads++ == 0) return first.future;
    return Future.value([]);
  }
}

void main() {
  test('reset disposes the old detail and fences a delayed result', () async {
    late _DelayedHistory history;
    final container = ProviderContainer(
      overrides: [
        smsHistoryServiceProvider.overrideWith(
          (ref) => history = _DelayedHistory(ref),
        ),
        smsHistoryRecordsProvider.overrideWith((ref) => []),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      smsThreadDetailPaginatedProvider('+111'),
      (_, _) {},
    );
    addTearDown(subscription.close);
    await Future<void>.delayed(Duration.zero);
    final old = container.read(
      smsThreadDetailPaginatedProvider('+111').notifier,
    );
    container.read(historyChangeSignalProvider.notifier).state++;
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(smsThreadDetailPaginatedProvider('+111').notifier),
      isNot(same(old)),
    );
    final now = DateTime(2026);
    history.first.complete([
      SmsHistoryRecord(
        SmsMessage(
          id: 'old',
          threadId: '',
          address: '+111',
          body: 'old',
          encrypted: '',
          direction: 'incoming',
          status: 'received',
          timestamp: now,
          createdAt: now,
        ),
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(smsThreadDetailPaginatedProvider('+111')).items,
      isEmpty,
    );
  });
}
