import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/facade/legacy_queue_failure_event.dart';

final legacyQueueFailureServiceProvider = Provider<LegacyQueueFailureService>(
  LegacyQueueFailureService.new,
);

class LegacyQueueFailureService {
  LegacyQueueFailureService(this._ref);
  final Ref _ref;

  Future<void> dispatch(LegacyQueueFailureEvent event) {
    switch (event.kind) {
      case LegacyQueueFailureKind.sms:
        return _ref
            .read(smsFacadeProvider.notifier)
            .updateStatus(event.entryId, 'failed');
      case LegacyQueueFailureKind.call:
        return _ref
            .read(callFacadeProvider.notifier)
            .updateStatus(event.entryId, 'failed');
    }
  }
}
