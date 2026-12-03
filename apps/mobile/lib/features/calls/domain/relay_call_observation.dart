import 'dart:convert';

/// A call observation, not an instruction to perform a platform action.
class RelayCallObservation {
  const RelayCallObservation({
    required this.callId,
    required this.number,
    required this.contactName,
    required this.observedAt,
    required this.notAfter,
    this.sequence = 0,
  });

  static const messageType = 'mirrorline.call.incoming.v1';
  static const maxBytes = 4096;
  static const purpose = 'callObservation';
  static const maxValidityMs = 10 * 60 * 1000;
  static const _maxDateMillis = 8640000000000000;

  final String callId;
  final String number;
  final String contactName;
  final int observedAt, notAfter;
  final int sequence;

  Map<String, Object> toJson() => {
    'version': 1,
    'callId': callId,
    'sequence': sequence,
    'number': number,
    'contactName': contactName,
    'observedAt': observedAt,
    'notAfter': notAfter,
    'purpose': purpose,
  };

  List<int> encode() {
    _validate();
    final encoded = utf8.encode(jsonEncode(toJson()));
    if (encoded.length > maxBytes) {
      throw const FormatException('Invalid call observation');
    }
    return encoded;
  }

  factory RelayCallObservation.decode(List<int> bytes) {
    if (bytes.length > maxBytes) {
      throw const FormatException('Invalid call observation');
    }
    final text = utf8.decode(bytes);
    final value = jsonDecode(text);
    if (value is! Map<String, dynamic> ||
        jsonEncode(value) != text ||
        value.length != 8 ||
        !value.keys.toSet().containsAll({
          'version',
          'callId',
          'sequence',
          'number',
          'contactName',
          'observedAt',
          'notAfter',
          'purpose',
        }) ||
        value['version'] is! int ||
        value['version'] != 1 ||
        value['callId'] is! String ||
        value['sequence'] is! int ||
        value['number'] is! String ||
        value['contactName'] is! String ||
        value['observedAt'] is! int ||
        value['notAfter'] is! int ||
        value['purpose'] != purpose) {
      throw const FormatException('Invalid call observation');
    }
    final observation = RelayCallObservation(
      callId: value['callId'] as String,
      sequence: value['sequence'] as int,
      number: value['number'] as String,
      contactName: value['contactName'] as String,
      observedAt: value['observedAt'] as int,
      notAfter: value['notAfter'] as int,
    );
    observation._validate();
    return observation;
  }

  void _validate() {
    if (sequence != 0 ||
        callId.isEmpty ||
        callId.length > 128 ||
        number.length > 128 ||
        contactName.length > 256 ||
        observedAt < 0 ||
        observedAt > _maxDateMillis ||
        notAfter > _maxDateMillis ||
        notAfter <= observedAt ||
        notAfter - observedAt > maxValidityMs) {
      throw const FormatException('Invalid call observation');
    }
  }
}

/// Inputs must come from authenticated envelope/session and trusted policy
/// facades, never from the decrypted call payload. This model performs no I/O.
class CallObservationContext {
  const CallObservationContext({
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
    this.explicitCallConsent = false,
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
  final bool explicitCallConsent;
  final bool capabilityAvailable;
}

/// Caller explicitly chooses freshness limits; no delivery or OS action occurs.
bool allowsCallObservation({
  required RelayCallObservation observation,
  required CallObservationContext context,
  required DateTime now,
  required Duration maxAge,
  required Duration futureTolerance,
}) {
  try {
    observation._validate();
    if (observation.encode().length > RelayCallObservation.maxBytes ||
        maxAge <= Duration.zero ||
        futureTolerance < Duration.zero) {
      return false;
    }
    final at = DateTime.fromMillisecondsSinceEpoch(
      observation.observedAt,
      isUtc: true,
    );
    final current = now.toUtc();
    if (!DateTime.fromMillisecondsSinceEpoch(
          observation.notAfter,
          isUtc: true,
        ).isAfter(current) ||
        at.isBefore(current.subtract(maxAge)) ||
        at.isAfter(current.add(futureTolerance))) {
      return false;
    }
    return context.verifiedEnvelope &&
        context.sessionCurrent &&
        context.pairedAndTrusted &&
        context.explicitCallConsent &&
        context.capabilityAvailable &&
        context.signedMessageType == RelayCallObservation.messageType &&
        context.senderRole == 'SOURCE' &&
        context.recipientRole == 'MAIN' &&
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
