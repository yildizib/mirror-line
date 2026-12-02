import 'dart:convert';

// This schema does not authorize delivery or execution of an SMS action.
const _maximumPayloadBytes = 6000;
const _maximumTimestamp = 8640000000000000;

Map<String, dynamic> _decode(List<int> bytes, Set<String> keys) {
  if (bytes.length > _maximumPayloadBytes) {
    throw const FormatException('SMS payload too large');
  }
  final value = jsonDecode(utf8.decode(bytes));
  if (value is! Map<String, dynamic> ||
      value.length != keys.length ||
      !value.keys.toSet().containsAll(keys) ||
      value['version'] is! int ||
      value['version'] != 1) {
    throw const FormatException('Invalid SMS payload');
  }
  return value;
}

String _text(
  Map<String, dynamic> value,
  String key,
  int max, {
  bool required = false,
}) {
  final field = value[key];
  if (field is! String || field.length > max || (required && field.isEmpty)) {
    throw FormatException('Invalid SMS $key');
  }
  return field;
}

int _timestamp(Map<String, dynamic> value) {
  final timestamp = value['timestamp'];
  if (timestamp is! int || timestamp < 0 || timestamp > _maximumTimestamp) {
    throw const FormatException('Invalid SMS timestamp');
  }
  return timestamp;
}

List<int> _encode(Map<String, Object?> value) {
  final bytes = utf8.encode(jsonEncode(value));
  if (bytes.length > _maximumPayloadBytes) {
    throw const FormatException('SMS payload too large');
  }
  return bytes;
}

const _messageKeys = {
  'version',
  'id',
  'address',
  'contactName',
  'body',
  'threadId',
  'timestamp',
};

/// A Source-observed inbound SMS, independent of transport credentials.
class RelaySmsIncomingPayload {
  const RelaySmsIncomingPayload({
    required this.id,
    required this.address,
    required this.contactName,
    required this.body,
    required this.threadId,
    required this.timestamp,
    required this.notAfter,
  });
  static const messageType = 'mirrorline.sms.incoming.v1';
  static const purpose = 'smsObservation';
  static const maxValidityMs = 24 * 60 * 60 * 1000;
  final String id, address, contactName, body, threadId;
  final int timestamp, notAfter;
  Map<String, Object?> toJson() => {
    'version': 1,
    'id': id,
    'address': address,
    'contactName': contactName,
    'body': body,
    'threadId': threadId,
    'timestamp': timestamp,
    'notAfter': notAfter,
    'purpose': purpose,
  };
  List<int> encode() {
    final bytes = _encode(toJson());
    RelaySmsIncomingPayload.decode(bytes);
    return bytes;
  }

  factory RelaySmsIncomingPayload.decode(List<int> bytes) {
    final v = _decode(bytes, {..._messageKeys, 'purpose', 'notAfter'});
    if (jsonEncode(v) != utf8.decode(bytes)) {
      throw const FormatException('Noncanonical SMS observation');
    }
    final timestamp = _timestamp(v);
    final notAfter = v['notAfter'];
    if (v['purpose'] != purpose ||
        notAfter is! int ||
        notAfter > _maximumTimestamp ||
        notAfter <= timestamp ||
        notAfter - timestamp > maxValidityMs) {
      throw const FormatException('Invalid SMS observation validity');
    }
    return RelaySmsIncomingPayload(
      id: _text(v, 'id', 256, required: true),
      address: _text(v, 'address', 256),
      contactName: _text(v, 'contactName', 256),
      body: _text(v, 'body', 4096),
      threadId: _text(v, 'threadId', 256),
      timestamp: timestamp,
      notAfter: notAfter,
    );
  }
}

/// A proposed Main-to-Source SMS action; authorization belongs to its caller.
class RelaySmsOutgoingPayload {
  const RelaySmsOutgoingPayload({
    required this.id,
    required this.address,
    required this.contactName,
    required this.body,
    required this.threadId,
    required this.timestamp,
  });
  static const messageType = 'mirrorline.sms.outgoing.v1';
  final String id, address, contactName, body, threadId;
  final int timestamp;
  Map<String, Object?> toJson() => {
    'version': 1,
    'id': id,
    'address': address,
    'contactName': contactName,
    'body': body,
    'threadId': threadId,
    'timestamp': timestamp,
  };
  List<int> encode() {
    final bytes = _encode(toJson());
    RelaySmsOutgoingPayload.decode(bytes);
    return bytes;
  }

  factory RelaySmsOutgoingPayload.decode(List<int> bytes) {
    final v = _decode(bytes, _messageKeys);
    return RelaySmsOutgoingPayload(
      id: _text(v, 'id', 256, required: true),
      address: _text(v, 'address', 256, required: true),
      contactName: _text(v, 'contactName', 256),
      body: _text(v, 'body', 4096, required: true),
      threadId: _text(v, 'threadId', 256),
      timestamp: _timestamp(v),
    );
  }
}

enum RelaySmsStatus { sent, failed }

/// The Source's reported result for a specific outgoing SMS action.
class RelaySmsStatusPayload {
  const RelaySmsStatusPayload({required this.id, required this.status});
  static const messageType = 'mirrorline.sms.status.v1';
  final String id;
  final RelaySmsStatus status;
  Map<String, Object?> toJson() => {
    'version': 1,
    'id': id,
    'status': status.name,
  };
  List<int> encode() {
    final bytes = _encode(toJson());
    RelaySmsStatusPayload.decode(bytes);
    return bytes;
  }

  factory RelaySmsStatusPayload.decode(List<int> bytes) {
    final v = _decode(bytes, {'version', 'id', 'status'});
    final status = switch (v['status']) {
      'sent' => RelaySmsStatus.sent,
      'failed' => RelaySmsStatus.failed,
      _ => throw const FormatException('Invalid SMS status'),
    };
    return RelaySmsStatusPayload(
      id: _text(v, 'id', 256, required: true),
      status: status,
    );
  }
}
