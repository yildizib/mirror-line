import 'dart:convert';
import 'dart:typed_data';

/// Metadata bound inside local checkpoint/proof ciphertext. Token derivation
/// from the authenticated call ID is a future Facade responsibility.
final class MainCallCheckpointScope {
  MainCallCheckpointScope({
    required this.ownerUserId,
    required this.ownerDeviceId,
    required this.senderUserId,
    required this.senderDeviceId,
    required Uint8List callToken,
    required this.incomingMessageId,
  }) : _token = base64Encode(callToken) {
    if ([
          ownerUserId,
          ownerDeviceId,
          senderUserId,
          senderDeviceId,
          incomingMessageId,
        ].any((s) => s.isEmpty || s.length > 128) ||
        ownerUserId != senderUserId ||
        ownerDeviceId == senderDeviceId ||
        callToken.length != 32) {
      throw const FormatException('Invalid checkpoint scope');
    }
  }
  final String ownerUserId, ownerDeviceId, senderUserId, senderDeviceId;
  final String incomingMessageId, _token;
  Uint8List get callToken => base64Decode(_token);
  Map<String, Object> toJson() => {
    'ownerUserId': ownerUserId,
    'ownerDeviceId': ownerDeviceId,
    'senderUserId': senderUserId,
    'senderDeviceId': senderDeviceId,
    'callToken': _token,
    'incomingMessageId': incomingMessageId,
  };
  bool matches(MainCallCheckpointScope other) =>
      jsonEncode(toJson()) == jsonEncode(other.toJson());

  factory MainCallCheckpointScope._decode(Map<String, dynamic> value) {
    const fields = {
      'ownerUserId',
      'ownerDeviceId',
      'senderUserId',
      'senderDeviceId',
      'callToken',
      'incomingMessageId',
    };
    if (fields.any((key) => value[key] is! String)) {
      throw const FormatException('Invalid checkpoint scope');
    }
    final encoded = value['callToken'] as String;
    final token = base64Decode(encoded);
    if (base64Encode(token) != encoded) {
      throw const FormatException('Invalid token');
    }
    return MainCallCheckpointScope(
      ownerUserId: value['ownerUserId'] as String,
      ownerDeviceId: value['ownerDeviceId'] as String,
      senderUserId: value['senderUserId'] as String,
      senderDeviceId: value['senderDeviceId'] as String,
      callToken: token,
      incomingMessageId: value['incomingMessageId'] as String,
    );
  }
}

const _maxSequence = 2147483647;
Map<String, dynamic> _canonical(String text, Set<String> keys) {
  final value = jsonDecode(text);
  if (value is! Map<String, dynamic> ||
      value.length != keys.length ||
      !value.keys.toSet().containsAll(keys) ||
      jsonEncode(value) != text ||
      value['version'] is! int ||
      value['version'] != 1) {
    throw const FormatException('Invalid stored checkpoint');
  }
  return value;
}

const _scopeKeys = {
  'ownerUserId',
  'ownerDeviceId',
  'senderUserId',
  'senderDeviceId',
  'callToken',
  'incomingMessageId',
};

/// Immutable encrypted materialization. This value is neither authenticated
/// against a database row nor a durable checkpoint until a future caller does so.
final class StoredMainCallCheckpoint {
  StoredMainCallCheckpoint({
    required this.scope,
    required this.lastSequence,
    required this.revision,
    required this.callId,
    required this.number,
    required this.contactName,
    required this.status,
  }) {
    if (lastSequence < 0 ||
        lastSequence > _maxSequence ||
        revision < 1 ||
        revision > _maxSequence ||
        callId.isEmpty ||
        callId.length > 128 ||
        number.length > 128 ||
        contactName.length > 256 ||
        !{'ringing', 'answered', 'missed', 'ended'}.contains(status) ||
        (lastSequence == 0 && status != 'ringing')) {
      throw const FormatException('Invalid call checkpoint');
    }
  }
  final MainCallCheckpointScope scope;
  final int lastSequence, revision;
  final String callId, number, contactName, status;
  Map<String, Object> toJson() => {
    'version': 1,
    ...scope.toJson(),
    'lastSequence': lastSequence,
    'revision': revision,
    'callId': callId,
    'number': number,
    'contactName': contactName,
    'status': status,
  };
  String encode() => jsonEncode(toJson());
  bool matches({
    required MainCallCheckpointScope scope,
    required int lastSequence,
    required int revision,
  }) =>
      this.scope.matches(scope) &&
      this.lastSequence == lastSequence &&
      this.revision == revision;
  factory StoredMainCallCheckpoint.decode(String text) {
    final value = _canonical(text, {
      'version',
      ..._scopeKeys,
      'lastSequence',
      'revision',
      'callId',
      'number',
      'contactName',
      'status',
    });
    if (value['lastSequence'] is! int ||
        value['revision'] is! int ||
        [
          'callId',
          'number',
          'contactName',
          'status',
        ].any((k) => value[k] is! String)) {
      throw const FormatException('Invalid call checkpoint');
    }
    return StoredMainCallCheckpoint(
      scope: MainCallCheckpointScope._decode(value),
      lastSequence: value['lastSequence'] as int,
      revision: value['revision'] as int,
      callId: value['callId'] as String,
      number: value['number'] as String,
      contactName: value['contactName'] as String,
      status: value['status'] as String,
    );
  }
}

/// Per-consumed-message encrypted binding; retention and replay semantics are
/// not implemented by this value.
final class StoredMainCallConsumedProof {
  StoredMainCallConsumedProof({
    required this.scope,
    required this.sequence,
    required this.messageId,
    required Uint8List digest,
  }) : _digest = base64Encode(digest) {
    if (sequence < 1 ||
        sequence > _maxSequence ||
        messageId.isEmpty ||
        messageId.length > 128 ||
        digest.length != 32) {
      throw const FormatException('Invalid consumed call proof');
    }
  }
  final MainCallCheckpointScope scope;
  final int sequence;
  final String messageId, _digest;
  Uint8List get digest => base64Decode(_digest);
  Map<String, Object> toJson() => {
    'version': 1,
    ...scope.toJson(),
    'sequence': sequence,
    'messageId': messageId,
    'digest': _digest,
  };
  String encode() => jsonEncode(toJson());
  bool matches({
    required MainCallCheckpointScope scope,
    required int sequence,
    required String messageId,
    required Uint8List digest,
  }) =>
      this.scope.matches(scope) &&
      this.sequence == sequence &&
      this.messageId == messageId &&
      _digest == base64Encode(digest);
  factory StoredMainCallConsumedProof.decode(String text) {
    final value = _canonical(text, {
      'version',
      ..._scopeKeys,
      'sequence',
      'messageId',
      'digest',
    });
    if (value['sequence'] is! int ||
        value['messageId'] is! String ||
        value['digest'] is! String) {
      throw const FormatException('Invalid consumed call proof');
    }
    final encoded = value['digest'] as String;
    final digest = base64Decode(encoded);
    if (base64Encode(digest) != encoded) {
      throw const FormatException('Invalid digest');
    }
    return StoredMainCallConsumedProof(
      scope: MainCallCheckpointScope._decode(value),
      sequence: value['sequence'] as int,
      messageId: value['messageId'] as String,
      digest: digest,
    );
  }
}
