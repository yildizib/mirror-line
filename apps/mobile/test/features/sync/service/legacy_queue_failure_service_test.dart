import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/facade/legacy_queue_failure_event.dart';
import 'package:mirrorline/features/sync/service/legacy_queue_failure_service.dart';

class _CallFacade extends CallFacade {
  _CallFacade(Ref ref)
    : super(
        ref: ref,
        logger: Logger(),
        isSource: () => false,
        sendOrQueue: (_, _) async => true,
        notify:
            ({required id, required title, required body, payload}) async {},
      );
  final updates = <String>[];
  @override
  Future<void> load() async {}
  @override
  Future<void> updateStatus(String id, String status) async {
    updates.add('$id:$status');
  }
}

class _SmsFacade extends SmsFacade {
  _SmsFacade(Ref ref)
    : super(
        ref: ref,
        logger: Logger(),
        isSource: () => false,
        sendOrQueue: (_, _) async => true,
        notify:
            ({required id, required title, required body, payload}) async {},
      );
  final updates = <String>[];
  @override
  Future<void> load() async {}
  @override
  Future<void> updateStatus(String id, String status) async {
    updates.add('$id:$status');
  }
}

void main() {
  test(
    'terminal failures reach the matching facade with failed status',
    () async {
      final container = ProviderContainer(
        overrides: [
          callFacadeProvider.overrideWith((ref) => _CallFacade(ref)),
          smsFacadeProvider.overrideWith((ref) => _SmsFacade(ref)),
          legacyQueueFailureDispatcherProvider.overrideWith(
            (ref) => ref.read(legacyQueueFailureServiceProvider).dispatch,
          ),
        ],
      );
      addTearDown(container.dispose);
      final dispatch = container.read(legacyQueueFailureDispatcherProvider);
      await dispatch(
        const LegacyQueueFailureEvent(
          kind: LegacyQueueFailureKind.sms,
          entryId: 'sms-id',
        ),
      );
      await dispatch(
        const LegacyQueueFailureEvent(
          kind: LegacyQueueFailureKind.call,
          entryId: 'call-id',
        ),
      );
      expect(
        (container.read(smsFacadeProvider.notifier) as _SmsFacade).updates,
        ['sms-id:failed'],
      );
      expect(
        (container.read(callFacadeProvider.notifier) as _CallFacade).updates,
        ['call-id:failed'],
      );
    },
  );
}
