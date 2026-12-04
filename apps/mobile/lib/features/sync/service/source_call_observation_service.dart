import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';

/// Unwired ringing-only path. The caller must keep subsequent call transitions
/// off the legacy transport; server status and caller-info parity is not yet
/// implemented. Queue admission does not mean server delivery.
final class SourceCallObservationService {
  SourceCallObservationService({
    required CallFacade calls,
    required SourceObservationOutboxService outbox,
  }) : _calls = calls,
       _outbox = outbox;

  final CallFacade _calls;
  final SourceObservationOutboxService _outbox;

  /// Persists the local ringing event, then queues its signed observation.
  /// Failure propagates and never falls back to the legacy transport.
  Future<String> recordAndQueue(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
    bool Function()? current,
  }) async {
    final event = await _calls.recordNativeRinging(
      data,
      id: id,
      now: now,
      current: current,
    );
    final observedAt = event.timestamp.millisecondsSinceEpoch;
    return _outbox.enqueueCall(
      RelayCallObservation(
        callId: event.id,
        number: event.number,
        contactName: event.contactName,
        observedAt: observedAt,
        notAfter: observedAt + RelayCallObservation.maxValidityMs,
      ),
      lease,
    );
  }

  /// Tries only the exact message admitted by the same outbox instance.
  Future<bool> retry(String messageId) => _outbox.retry(messageId);
}
// ignore_for_file: prefer_initializing_formals
