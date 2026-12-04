import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';

/// Authenticated envelope and trusted local policy inputs, never payload fields.
/// This value does not establish consent, persist a claim, or execute an SMS.
class SmsActionContext {
  const SmsActionContext({
    required this.signedMessageType,
    required this.sessionUserId,
    required this.sessionDeviceId,
    required this.senderUserId,
    required this.senderDeviceId,
    required this.recipientUserId,
    required this.recipientDeviceId,
    required this.senderRole,
    required this.recipientRole,
    this.verifiedEnvelope = false,
    this.sessionCurrent = false,
    this.pairedAndTrusted = false,
    this.explicitSmsConsent = false,
    this.capabilityAvailable = false,
  });

  final String signedMessageType;
  final String sessionUserId;
  final String sessionDeviceId;
  final String senderUserId;
  final String senderDeviceId;
  final String recipientUserId;
  final String recipientDeviceId;
  final String senderRole;
  final String recipientRole;
  final bool verifiedEnvelope;
  final bool sessionCurrent;
  final bool pairedAndTrusted;
  final bool explicitSmsConsent;
  final bool capabilityAvailable;
}

/// Evaluates a proposed action only. Callers must choose appropriate limits,
/// recheck authorization and durably handle uncertain platform outcomes.
bool allowsSmsAction({
  required RelaySmsOutgoingPayload action,
  required SmsActionContext context,
  required DateTime now,
  required Duration maxAge,
  required Duration futureTolerance,
}) {
  try {
    action.encode();
    if (maxAge <= Duration.zero || futureTolerance < Duration.zero) {
      return false;
    }
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      action.timestamp,
      isUtc: true,
    );
    final current = now.toUtc();
    if (timestamp.isBefore(current.subtract(maxAge)) ||
        timestamp.isAfter(current.add(futureTolerance))) {
      return false;
    }
    return context.verifiedEnvelope &&
        context.sessionCurrent &&
        context.pairedAndTrusted &&
        context.explicitSmsConsent &&
        context.capabilityAvailable &&
        context.signedMessageType == RelaySmsOutgoingPayload.messageType &&
        context.senderRole == 'MAIN' &&
        context.recipientRole == 'SOURCE' &&
        context.sessionUserId.isNotEmpty &&
        context.sessionDeviceId.isNotEmpty &&
        context.senderDeviceId.isNotEmpty &&
        context.recipientDeviceId.isNotEmpty &&
        context.senderDeviceId != context.recipientDeviceId &&
        context.senderUserId == context.sessionUserId &&
        context.recipientUserId == context.sessionUserId &&
        context.recipientDeviceId == context.sessionDeviceId;
  } on FormatException {
    return false;
  } on ArgumentError {
    return false;
  }
}
