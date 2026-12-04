import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';

/// Unwired, in-memory guard for one observation's captured Source lease.
/// The caller must derive [notAfter] from the exact validated DTO and provide
/// the returned message ID on retries. This guard is not durable consent.
final class SourceObservationLeaseGuard {
  SourceObservationLeaseGuard({
    required this.consent,
    required this.lease,
    required this.notAfter,
    DateTime Function()? clock,
    bool Function()? additionalCurrent,
  }) : _clock = clock ?? DateTime.now,
       _additionalCurrent = additionalCurrent ?? _alwaysCurrent;

  final SourcePurposeConsentService consent;
  final CapturedSourcePurposeLease lease;
  final DateTime notAfter;
  final DateTime Function() _clock;
  final bool Function() _additionalCurrent;
  static bool _alwaysCurrent() => true;
  String? _boundMessageId;

  /// Pure local fence for SQLite admission; never performs resolver I/O.
  bool admissionCurrent({
    required String messageId,
    required String messageType,
    required String peerDeviceId,
  }) =>
      (lease.purpose == SourcePurpose.callObservation &&
              (messageType == RelayCallObservation.messageType ||
                  messageType == RelayCallStatus.messageType ||
                  messageType == RelayCallInfo.messageType) ||
          lease.purpose == SourcePurpose.smsObservation &&
              messageType == RelaySmsIncomingPayload.messageType) &&
      peerDeviceId == lease.main &&
      messageId.isNotEmpty &&
      _boundMessageId == messageId &&
      notAfter.isAfter(_clock()) &&
      _additionalCurrent() &&
      consent.capturedInMemoryCurrent(lease);

  Future<bool> authorize({
    required String messageType,
    required String peerDeviceId,
    String? messageId,
  }) async {
    final allowed = switch (lease.purpose) {
      SourcePurpose.callObservation => {
        RelayCallObservation.messageType,
        RelayCallStatus.messageType,
        RelayCallInfo.messageType,
      }.contains(messageType),
      SourcePurpose.smsObservation =>
        messageType == RelaySmsIncomingPayload.messageType,
      _ => false,
    };
    if (!_additionalCurrent() ||
        !allowed ||
        peerDeviceId != lease.main ||
        !notAfter.isAfter(_clock()) ||
        (messageId != null && messageId.isEmpty) ||
        (_boundMessageId != null && messageId != _boundMessageId)) {
      return false;
    }
    final current = await consent.capturedCurrent(
      lease,
      purpose: lease.purpose,
      user: lease.user,
      source: lease.source,
      main: peerDeviceId,
    );
    if (!_additionalCurrent() ||
        !current ||
        !notAfter.isAfter(_clock()) ||
        (_boundMessageId != null && messageId != _boundMessageId)) {
      return false;
    }
    if (messageId != null) _boundMessageId ??= messageId;
    return true;
  }
}
