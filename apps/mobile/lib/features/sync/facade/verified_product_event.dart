import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Product messages only, after authenticated decryption and replay checks.
enum VerifiedProductKind { call, sms, notification }

class VerifiedProductEvent {
  const VerifiedProductEvent({
    required this.kind,
    required this.type,
    required this.payload,
    required this.messageId,
    required this.encryptedPayload,
    required this.receivedAt,
  });

  final VerifiedProductKind kind;
  final String type;
  final Map<String, dynamic> payload;
  final String messageId;
  final String encryptedPayload;
  final DateTime receivedAt;
}

typedef VerifiedProductEventDispatcher =
    Future<void> Function(VerifiedProductEvent event);

/// Missing production composition must never silently drop a verified event.
final verifiedProductEventDispatcherProvider =
    Provider<VerifiedProductEventDispatcher>(
      (_) =>
          (_) async =>
              throw StateError('Verified product dispatcher unavailable'),
    );
