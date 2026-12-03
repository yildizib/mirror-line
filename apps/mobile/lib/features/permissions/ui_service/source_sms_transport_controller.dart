import 'package:flutter_riverpod/flutter_riverpod.dart';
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
