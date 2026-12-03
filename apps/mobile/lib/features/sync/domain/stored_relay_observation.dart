import 'dart:convert';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';

/// Encrypted local projection binding; this is not a wire envelope.
class StoredRelayObservation {
  const StoredRelayObservation({
    required this.ownerUserId,
    required this.ownerDeviceId,
    required this.senderUserId,
    required this.senderDeviceId,
    required this.messageId,
    required this.observedAt,
    required this.messageType,
    required this.payload,
  });
  final String ownerUserId,
      ownerDeviceId,
      senderUserId,
      senderDeviceId,
      messageId,
      messageType,
      payload;
  final int observedAt;
  Map<String, Object> toJson() => {
    'version': 1,
    'ownerUserId': ownerUserId,
    'ownerDeviceId': ownerDeviceId,
    'senderUserId': senderUserId,
    'senderDeviceId': senderDeviceId,
    'messageId': messageId,
    'observedAt': observedAt,
    'messageType': messageType,
    'payload': payload,
  };
  String encode() {
    _validate();
    return jsonEncode(toJson());
  }

  factory StoredRelayObservation.decode(String text) {
    final value = jsonDecode(text);
    const keys = {
      'version',
      'ownerUserId',
      'ownerDeviceId',
      'senderUserId',
      'senderDeviceId',
      'messageId',
      'observedAt',
      'messageType',
      'payload',
    };
    if (value is! Map<String, dynamic> ||
        value.length != keys.length ||
        !value.keys.toSet().containsAll(keys) ||
        jsonEncode(value) != text ||
        value['version'] != 1 ||
        value['version'] is! int ||
        value['observedAt'] is! int ||
        [
          'ownerUserId',
          'ownerDeviceId',
          'senderUserId',
          'senderDeviceId',
          'messageId',
          'messageType',
          'payload',
        ].any((k) => value[k] is! String)) {
      throw const FormatException('Invalid stored observation');
    }
    final result = StoredRelayObservation(
      ownerUserId: value['ownerUserId'] as String,
      ownerDeviceId: value['ownerDeviceId'] as String,
      senderUserId: value['senderUserId'] as String,
      senderDeviceId: value['senderDeviceId'] as String,
      messageId: value['messageId'] as String,
      observedAt: value['observedAt'] as int,
      messageType: value['messageType'] as String,
      payload: value['payload'] as String,
    );
    result._validate();
    return result;
  }
  void _validate() {
    if ([
          ownerUserId,
          ownerDeviceId,
          senderUserId,
          senderDeviceId,
          messageId,
        ].any((s) => s.isEmpty || s.length > 128) ||
        ownerUserId != senderUserId ||
        ownerDeviceId == senderDeviceId ||
        utf8.encode(payload).length > 6000) {
      throw const FormatException('Invalid stored observation scope');
    }
    final at = switch (messageType) {
      RelayCallObservation.messageType => RelayCallObservation.decode(
        utf8.encode(payload),
      ).observedAt,
      RelaySmsIncomingPayload.messageType => RelaySmsIncomingPayload.decode(
        utf8.encode(payload),
      ).timestamp,
      _ => throw const FormatException('Invalid stored observation type'),
    };
    if (at != observedAt) {
      throw const FormatException('Invalid stored observation timestamp');
    }
  }
}
