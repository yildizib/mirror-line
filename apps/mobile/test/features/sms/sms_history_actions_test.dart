import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sms/service/sms_history_service.dart';
import 'package:mirrorline/features/sms/ui_service/sms_thread_provider.dart';

class _FailingHistory extends SmsHistoryService {
  _FailingHistory(super.ref);
  final removed = <String>[];

  @override
  Future<void> removeThread(String address) async {
    removed.add(address);
    if (address == 'second') throw StateError('delete failed');
  }
}

void main() {
  test(
    'bulk deletion preserves order and stops on the first failure',
    () async {
      late _FailingHistory service;
      final container = ProviderContainer(
        overrides: [
          smsHistoryServiceProvider.overrideWith(
            (ref) => service = _FailingHistory(ref),
          ),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(smsHistoryActionsProvider).removeThreads([
          'first',
          'second',
          'third',
        ]),
        throwsStateError,
      );
      expect(service.removed, ['first', 'second']);
    },
  );
}
