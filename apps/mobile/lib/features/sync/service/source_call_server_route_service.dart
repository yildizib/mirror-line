// ignore_for_file: prefer_initializing_formals

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/service/source_call_observation_service.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';

final sourceCallServerRouteServiceProvider =
    FutureProvider<SourceCallServerRouteService?>((ref) async {
      final relay = await ref.watch(encryptedRelayFacadeProvider.future);
      if (relay == null) return null;
      final consent = ref.read(sourcePurposeConsentServiceProvider);
      return SourceCallServerRouteService(
        consent: consent,
        create: (current) => SourceCallObservationService(
          calls: ref.read(callFacadeProvider.notifier),
          outbox: SourceObservationOutboxService(
            relay: relay,
            consent: consent,
            additionalCurrent: current,
          ),
        ),
      );
    });

/// One selected incoming ring; no polling or alternative transport.
class SourceCallServerRouteService {
  SourceCallServerRouteService({
    required SourcePurposeConsentService consent,
    required SourceCallObservationService Function(bool Function()) create,
  }) : _consent = consent,
       _create = create;
  final SourcePurposeConsentService _consent;
  final SourceCallObservationService Function(bool Function()) _create;

  Future<void> send(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
    required bool Function() current,
  }) async {
    if (!current() ||
        !await _consent.capturedCurrent(
          lease,
          purpose: SourcePurpose.callObservation,
          user: lease.user,
          source: lease.source,
          main: lease.main,
        ) ||
        !current()) {
      throw StateError('Call route unavailable');
    }
    final observations = _create(current);
    final messageId = await observations.recordAndQueue(
      data,
      id: id,
      now: now,
      lease: lease,
      current: current,
    );
    if (!current() || !await observations.retry(messageId)) {
      throw StateError('Call server admission unavailable');
    }
  }
}
