import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_observation_service.dart';

/// Holds the auto-disposed relay for this provider's lifetime. No retry is
/// scheduled and a server error never selects another transport.
final sourceSmsNativeRouteServiceProvider =
    FutureProvider<SourceSmsNativeRouteService?>((ref) async {
      final relay = await ref.watch(encryptedRelayFacadeProvider.future);
      if (relay == null) return null;
      final consent = ref.read(sourcePurposeConsentServiceProvider);
      return SourceSmsNativeRouteService(
        SourceSmsObservationService(
          sms: ref.read(smsFacadeProvider.notifier),
          outbox: SourceObservationOutboxService(
            relay: relay,
            consent: consent,
          ),
        ),
      );
    });

class SourceSmsNativeRouteService {
  SourceSmsNativeRouteService(this._observations);
  final SourceSmsObservationService _observations;

  Future<void> send(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
  }) async {
    final messageId = await _observations.recordAndEnqueue(
      data,
      id: id,
      now: now,
      lease: lease,
    );
    if (!await _observations.retry(messageId)) {
      throw StateError('SMS server admission unavailable');
    }
  }
}
