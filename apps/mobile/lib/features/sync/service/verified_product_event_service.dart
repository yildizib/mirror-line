import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/facade/verified_product_event.dart';

final verifiedProductEventServiceProvider =
    Provider<VerifiedProductEventService>(VerifiedProductEventService.new);

class VerifiedProductEventService {
  VerifiedProductEventService(this._ref);
  final Ref _ref;

  Future<void> dispatch(VerifiedProductEvent event) {
    switch (event.kind) {
      case VerifiedProductKind.call:
        return _ref
            .read(callFacadeProvider.notifier)
            .handleVerifiedEvent(
              event.type,
              event.payload,
              event.messageId,
              event.encryptedPayload,
              event.receivedAt,
            );
      case VerifiedProductKind.sms:
        return _ref
            .read(smsFacadeProvider.notifier)
            .handleVerifiedEvent(
              event.type,
              event.payload,
              event.messageId,
              event.encryptedPayload,
              event.receivedAt,
            );
      case VerifiedProductKind.notification:
        return _ref
            .read(notificationFacadeProvider.notifier)
            .handleVerifiedEvent(
              event.type,
              event.payload,
              event.messageId,
              event.encryptedPayload,
              event.receivedAt,
            );
    }
  }
}
