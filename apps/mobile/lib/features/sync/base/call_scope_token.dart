import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

/// Derives opaque, local-only identifiers for persisted call scopes.
abstract final class CallScopeToken {
  static const _purpose = 'mirrorline.local.call-scope.v1';

  static Future<Uint8List> derive({
    required SecretKey localKey,
    required String ownerUserId,
    required String ownerDeviceId,
    required String peerDeviceId,
    required String callId,
  }) async {
    final fields = [ownerUserId, ownerDeviceId, peerDeviceId, callId];
    if (fields.any((field) => field.isEmpty)) {
      throw ArgumentError('Call scope fields must not be empty.');
    }
    final key = await localKey.extractBytes();
    if (key.length != 32) {
      throw ArgumentError('Local database key must be 32 bytes.');
    }
    final purposeKey = crypto.Hmac(
      crypto.sha256,
      key,
    ).convert(utf8.encode(_purpose)).bytes;
    final input = BytesBuilder(copy: false);
    for (final value in fields) {
      final bytes = utf8.encode(value);
      if (bytes.length > 0xffffffff) {
        throw ArgumentError('Call scope field is too long.');
      }
      final length = ByteData(4)..setUint32(0, bytes.length, Endian.big);
      input.add(length.buffer.asUint8List());
      input.add(bytes);
    }
    return Uint8List.fromList(
      crypto.Hmac(crypto.sha256, purposeKey).convert(input.takeBytes()).bytes,
    );
  }
}
