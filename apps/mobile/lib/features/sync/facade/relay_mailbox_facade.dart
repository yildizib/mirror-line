import 'dart:convert';

import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';

export 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart'
    show RelayMailboxException;

class RelayReceipt {
  const RelayReceipt({
    required this.envelopeId,
    required this.acceptedAt,
    required this.expiresAt,
  });

  final String envelopeId;
  final DateTime acceptedAt;
  final DateTime expiresAt;
}

class RelayAcceptance {
  const RelayAcceptance(this.receipt, {required this.idempotent});

  final RelayReceipt receipt;
  final bool idempotent;
}

class RelayMessage {
  const RelayMessage(this.receipt, this.envelope);

  final RelayReceipt receipt;
  final SignedEnvelope envelope;
}

class RelayMailboxPage {
  const RelayMailboxPage(this.envelopes, this.nextCursor);

  final List<RelayMessage> envelopes;
  final String? nextCursor;
}

/// Transport boundary for already signed opaque envelopes. Consumers verify
/// and durably process a received envelope before acknowledging its receipt.
class RelayMailboxFacade {
  RelayMailboxFacade({
    required this.userId,
    required this.deviceId,
    required this._gateway,
    required this._accessToken,
  });

  final String userId;
  final String deviceId;
  final RelayMailboxGateway _gateway;
  final Future<String> Function() _accessToken;

  Future<RelayAcceptance> send(
    SignedEnvelope envelope, {
    Future<void> Function()? beforeRequest,
  }) async {
    envelope.validate();
    if (envelope.senderUserId != userId ||
        envelope.senderDeviceId != deviceId ||
        envelope.recipientUserId != userId) {
      throw const RelayMailboxException('AUTH_FORBIDDEN');
    }
    final token = await _accessToken();
    if (beforeRequest != null) await beforeRequest();
    final body = await _gateway.send(
      token,
      Map<String, Object?>.from(jsonDecode(envelope.encode()) as Map),
    );
    return _parse(() {
      final map = body as Map;
      return RelayAcceptance(
        _receipt(map),
        idempotent: map['idempotent'] as bool,
      );
    });
  }

  Future<RelayMailboxPage> pull({
    String? cursor,
    int limit = 50,
    Future<void> Function()? beforeRequest,
  }) async {
    if (limit < 1 || limit > 50) {
      throw const RelayMailboxException('VALIDATION_FAILED');
    }
    final token = await _accessToken();
    if (beforeRequest != null) await beforeRequest();
    final body = await _gateway.pull(token, cursor: cursor, limit: limit);
    return _parse(() {
      final map = body as Map;
      final rows = map['envelopes'] as List;
      final next = map['nextCursor'] as String?;
      if (rows.length > limit ||
          (next != null && (next.isEmpty || rows.isEmpty))) {
        _malformed();
      }
      final messages = rows.map((value) {
        final row = value as Map;
        final envelope = SignedEnvelope.decode(jsonEncode(row['envelope']));
        if (envelope.recipientUserId != userId ||
            envelope.recipientDeviceId != deviceId ||
            envelope.senderUserId != userId) {
          _malformed();
        }
        return RelayMessage(_receipt(row), envelope);
      });
      return RelayMailboxPage(List.unmodifiable(messages), next);
    });
  }

  Future<void> acknowledge(
    String envelopeId, {
    Future<void> Function()? beforeRequest,
  }) async {
    if (!_uuid.hasMatch(envelopeId)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final token = await _accessToken();
    if (beforeRequest != null) await beforeRequest();
    await _gateway.acknowledge(token, envelopeId);
  }

  RelayReceipt _receipt(Map map) {
    final id = map['envelopeId'] as String;
    final acceptedAt = DateTime.parse(map['acceptedAt'] as String).toUtc();
    final expiresAt = DateTime.parse(map['expiresAt'] as String).toUtc();
    if (!_uuid.hasMatch(id) ||
        !expiresAt.isAfter(acceptedAt) ||
        expiresAt.difference(acceptedAt) > const Duration(days: 7)) {
      _malformed();
    }
    return RelayReceipt(
      envelopeId: id,
      acceptedAt: acceptedAt,
      expiresAt: expiresAt,
    );
  }

  T _parse<T>(T Function() parse) {
    try {
      return parse();
    } catch (_) {
      _malformed();
    }
  }

  Never _malformed() => throw const RelayMailboxException('MALFORMED_RESPONSE');

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
}
