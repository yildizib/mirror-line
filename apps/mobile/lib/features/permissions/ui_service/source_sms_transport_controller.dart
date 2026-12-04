import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/foreground_sms_ingress_service.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';

export 'package:mirrorline/features/sync/domain/source_sms_transport.dart';

final sourceSmsTransportControllerProvider =
    FutureProvider<SourceSmsTransport?>((ref) async {
      final service = ref.read(sourceSmsTransportServiceProvider);
      final subscription = service.sessionChanges.listen((_) {
        ref.invalidateSelf();
      });
      ref.onDispose(subscription.cancel);
      return service.read();
    });

final sourceSmsTransportSelectionProvider =
    Provider<Future<void> Function(SourceSmsTransport)>((ref) {
      return (value) async {
        try {
          await ref.read(sourceSmsTransportServiceProvider).select(value);
        } finally {
          ref.invalidate(sourceSmsTransportControllerProvider);
        }
      };
    });

final sourceSmsPreRecordWarningProvider = StreamProvider<bool>((ref) {
  final ingress = ref.read(foregroundSmsIngressServiceProvider);
  return Stream.multi((controller) {
    final subscription = ingress.statusChanges.listen(controller.add);
    controller.add(ingress.preRecordUnavailable);
    controller.onCancel = subscription.cancel;
  });
});

final sourceSmsOutcomeUnconfirmedProvider = StreamProvider<bool>((ref) {
  final ingress = ref.read(foregroundSmsIngressServiceProvider);
  return Stream.multi((controller) {
    final subscription = ingress.outcomeChanges.listen(controller.add);
    controller.add(ingress.outcomeUnconfirmed);
    controller.onCancel = subscription.cancel;
  });
});
