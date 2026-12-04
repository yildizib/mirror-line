import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/source_call_transport_service.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';

export 'package:mirrorline/features/sync/domain/source_call_transport.dart';

final sourceCallTransportControllerProvider =
    FutureProvider<SourceCallTransport?>((ref) async {
      final service = ref.read(sourceCallTransportServiceProvider);
      final subscription = service.sessionChanges.listen(
        (_) => ref.invalidateSelf(),
      );
      ref.onDispose(subscription.cancel);
      return service.read();
    });

final sourceCallTransportSelectionProvider =
    Provider<Future<void> Function(SourceCallTransport)>((ref) {
      return (value) async {
        try {
          await ref.read(sourceCallTransportServiceProvider).select(value);
        } finally {
          ref.invalidate(sourceCallTransportControllerProvider);
        }
      };
    });
