import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/domain/source_sms_capture_policy.dart';
import 'package:mirrorline/features/sync/facade/source_sms_capture_facade.dart';

/// Unwired foreground-only local capture capability.
class SourceSmsCaptureService {
  SourceSmsCaptureService(this._facade, this._consent);
  final SourceSmsCaptureFacade _facade;
  final SourcePurposeConsentService _consent;

  Future<SourceSmsCaptureResult> capture({
    required CapturedSourcePurposeLease lease,
    required String eventId,
    required RelaySmsIncomingPayload payload,
    required bool Function() current,
  }) async {
    bool local() => current() && _consent.capturedInMemoryCurrent(lease);
    if (lease.purpose != SourcePurpose.smsObservation ||
        !local() ||
        !await _consent.capturedCurrent(
          lease,
          purpose: SourcePurpose.smsObservation,
          user: lease.user,
          source: lease.source,
          main: lease.main,
        ) ||
        !local()) {
      throw StateError('Capture permission unavailable');
    }
    final result = await _facade.capture(
      user: lease.user,
      source: lease.source,
      eventId: eventId,
      payload: payload,
      current: local,
    );
    if (!local() ||
        !await _consent.capturedCurrent(
          lease,
          purpose: SourcePurpose.smsObservation,
          user: lease.user,
          source: lease.source,
          main: lease.main,
        ) ||
        !local()) {
      throw StateError('Capture permission changed');
    }
    return result;
  }
}
