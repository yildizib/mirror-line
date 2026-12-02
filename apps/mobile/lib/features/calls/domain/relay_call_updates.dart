import 'dart:convert';

const _maxBytes = 4096;
const _maxTimestamp = 8640000000000000;

Map<String, dynamic> _decode(List<int> bytes, Set<String> keys) {
  if (bytes.length > _maxBytes) {
    throw const FormatException('Invalid call payload');
  }
  final value = jsonDecode(utf8.decode(bytes));
  if (value is! Map<String, dynamic> ||
      value.length != keys.length ||
      !value.keys.toSet().containsAll(keys) ||
      value['version'] is! int ||
      value['version'] != 1) {
    throw const FormatException('Invalid call payload');
  }
  return value;
}

String _id(Map<String, dynamic> value) {
  final id = value['callId'];
  if (id is! String || id.isEmpty || id.length > 128) {
    throw const FormatException('Invalid call ID');
  }
  return id;
}

int _timestamp(Map<String, dynamic> value) {
  final timestamp = value['observedAt'];
  if (timestamp is! int || timestamp < 0 || timestamp > _maxTimestamp) {
    throw const FormatException('Invalid call timestamp');
  }
  return timestamp;
}

String? _optionalText(Map<String, dynamic> value, String key, int max) {
  final field = value[key];
  if (field != null && (field is! String || field.length > max)) {
    throw const FormatException('Invalid call information');
  }
  return field as String?;
}

List<int> _encode(Map<String, Object?> value) {
  final bytes = utf8.encode(jsonEncode(value));
  if (bytes.length > _maxBytes) {
    throw const FormatException('Invalid call payload');
  }
  return bytes;
}

/// Source-observed status for an existing call; not an OS action.
class RelayCallStatus {
  const RelayCallStatus({
    required this.callId,
    required this.status,
    required this.observedAt,
  });
  static const messageType = 'mirrorline.call.status.v1';
  final String callId;
  final String status;
  final int observedAt;
  Map<String, Object?> toJson() => {
    'version': 1,
    'callId': callId,
    'status': status,
    'observedAt': observedAt,
  };
  List<int> encode() {
    final bytes = _encode(toJson());
    RelayCallStatus.decode(bytes);
    return bytes;
  }

  factory RelayCallStatus.decode(List<int> bytes) {
    final v = _decode(bytes, {'version', 'callId', 'status', 'observedAt'});
    final status = v['status'];
    if (status is! String ||
        !{'answered', 'missed', 'ended'}.contains(status)) {
      throw const FormatException('Invalid call status');
    }
    return RelayCallStatus(
      callId: _id(v),
      status: status,
      observedAt: _timestamp(v),
    );
  }
}

/// Source-observed enrichment; null means a field was not supplied.
class RelayCallInfo {
  const RelayCallInfo({
    required this.callId,
    required this.number,
    required this.contactName,
    required this.observedAt,
  });
  static const messageType = 'mirrorline.call.info.v1';
  final String callId;
  final String? number;
  final String? contactName;
  final int observedAt;
  Map<String, Object?> toJson() => {
    'version': 1,
    'callId': callId,
    'number': number,
    'contactName': contactName,
    'observedAt': observedAt,
  };
  List<int> encode() {
    final bytes = _encode(toJson());
    RelayCallInfo.decode(bytes);
    return bytes;
  }

  factory RelayCallInfo.decode(List<int> bytes) {
    final v = _decode(bytes, {
      'version',
      'callId',
      'number',
      'contactName',
      'observedAt',
    });
    return RelayCallInfo(
      callId: _id(v),
      number: _optionalText(v, 'number', 128),
      contactName: _optionalText(v, 'contactName', 256),
      observedAt: _timestamp(v),
    );
  }
}

/// A proposed Main-to-Source command. This schema does not authorize execution.
class RelayCallRejected {
  const RelayCallRejected({required this.callId, required this.observedAt});
  static const messageType = 'mirrorline.call.rejected.v1';
  final String callId;
  final int observedAt;
  Map<String, Object?> toJson() => {
    'version': 1,
    'callId': callId,
    'observedAt': observedAt,
  };
  List<int> encode() {
    final bytes = _encode(toJson());
    RelayCallRejected.decode(bytes);
    return bytes;
  }

  factory RelayCallRejected.decode(List<int> bytes) {
    final v = _decode(bytes, {'version', 'callId', 'observedAt'});
    return RelayCallRejected(callId: _id(v), observedAt: _timestamp(v));
  }
}
