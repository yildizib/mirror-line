import 'dart:convert';
import 'dart:typed_data';

import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';

/// Locally encrypted pending update binding, not an authenticated wire object.
/// The caller must derive the token from the authenticated call ID and scope.
final class StoredMainCallUpdate {
  StoredMainCallUpdate({
    required this.ownerUserId,
    required this.ownerDeviceId,
    required this.senderUserId,
    required this.senderDeviceId,
    required this.messageId,
    required this.messageType,
    required Uint8List callToken,
    required Uint8List digest,
    required this.createdAt,
    required this.sequence,
    required this.observedAt,
    required this.notAfter,
    required this.payload,
  }) : _callToken = base64Encode(callToken),
       _digest = base64Encode(digest);

  final String ownerUserId, ownerDeviceId, senderUserId, senderDeviceId;
  final String messageId, messageType, payload, _callToken, _digest;
  final int sequence, observedAt, notAfter, createdAt;
  Uint8List get callToken => base64Decode(_callToken);

  Map<String, Object> toJson() => {
    'version': 1,
    'ownerUserId': ownerUserId,
    'ownerDeviceId': ownerDeviceId,
    'senderUserId': senderUserId,
    'senderDeviceId': senderDeviceId,
    'messageId': messageId,
    'messageType': messageType,
    'callToken': _callToken,
    'digest': _digest,
    'createdAt': createdAt,
    'sequence': sequence,
    'observedAt': observedAt,
    'notAfter': notAfter,
    'payload': payload,
  };

  String encode() {
    _validate();
    return jsonEncode(toJson());
  }

  factory StoredMainCallUpdate.decode(String text) {
    final value = jsonDecode(text);
    const keys = {
      'version',
      'ownerUserId',
      'ownerDeviceId',
      'senderUserId',
      'senderDeviceId',
      'messageId',
      'messageType',
      'callToken',
      'digest',
      'createdAt',
      'sequence',
      'observedAt',
      'notAfter',
      'payload',
    };
    if (value is! Map<String, dynamic> ||
        value.length != keys.length ||
        !value.keys.toSet().containsAll(keys) ||
        jsonEncode(value) != text ||
        value['version'] is! int ||
        value['version'] != 1 ||
        [
          'sequence',
          'observedAt',
          'notAfter',
          'createdAt',
        ].any((k) => value[k] is! int) ||
        [
          'ownerUserId',
          'ownerDeviceId',
          'senderUserId',
          'senderDeviceId',
          'messageId',
          'messageType',
          'callToken',
          'digest',
          'payload',
        ].any((k) => value[k] is! String)) {
      throw const FormatException('Invalid stored call update');
    }
    final tokenText = value['callToken'] as String;
    final token = base64Decode(tokenText);
    if (base64Encode(token) != tokenText) {
      throw const FormatException('Invalid call token');
    }
    final digestText = value['digest'] as String;
    final digest = base64Decode(digestText);
    if (base64Encode(digest) != digestText) {
      throw const FormatException('Invalid call digest');
    }
    final result = StoredMainCallUpdate(
      ownerUserId: value['ownerUserId'] as String,
      ownerDeviceId: value['ownerDeviceId'] as String,
      senderUserId: value['senderUserId'] as String,
      senderDeviceId: value['senderDeviceId'] as String,
      messageId: value['messageId'] as String,
      messageType: value['messageType'] as String,
      callToken: token,
      digest: digest,
      createdAt: value['createdAt'] as int,
      sequence: value['sequence'] as int,
      observedAt: value['observedAt'] as int,
      notAfter: value['notAfter'] as int,
      payload: value['payload'] as String,
    );
    result._validate();
    return result;
  }

  /// Check against independently read database row metadata before use.
  bool matches({
    required String ownerUserId,
    required String ownerDeviceId,
    required String senderUserId,
    required String senderDeviceId,
    required String messageId,
    required String messageType,
    required Uint8List callToken,
    required Uint8List digest,
    required int createdAt,
    required int sequence,
    required int notAfter,
  }) =>
      this.ownerUserId == ownerUserId &&
      this.ownerDeviceId == ownerDeviceId &&
      this.senderUserId == senderUserId &&
      this.senderDeviceId == senderDeviceId &&
      this.messageId == messageId &&
      this.messageType == messageType &&
      _callToken == base64Encode(callToken) &&
      _digest == base64Encode(digest) &&
      this.createdAt == createdAt &&
      this.sequence == sequence &&
      this.notAfter == notAfter;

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
        callToken.length != 32 ||
        base64Decode(_digest).length != 32 ||
        createdAt < 0 ||
        createdAt >= notAfter ||
        utf8.encode(payload).length > 4096) {
      throw const FormatException('Invalid stored call update scope');
    }
    final (actualSequence, at, deadline) = switch (messageType) {
      RelayCallStatus.messageType => (() {
        final value = RelayCallStatus.decode(utf8.encode(payload));
        return (value.sequence, value.observedAt, value.notAfter);
      })(),
      RelayCallInfo.messageType => (() {
        final value = RelayCallInfo.decode(utf8.encode(payload));
        return (value.sequence, value.observedAt, value.notAfter);
      })(),
      _ => throw const FormatException('Invalid stored call update type'),
    };
    if (sequence != actualSequence ||
        observedAt != at ||
        notAfter != deadline) {
      throw const FormatException('Stored call update metadata mismatch');
    }
  }
}
