import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

/// Derives opaque, local-only identifiers for persisted call scopes.
abstract final class CallScopeToken {
  static const _purpose = 'mirrorline.local.call-scope.v1';
  static const _mainPurpose = 'mirrorline.local.main-call-scope.v1';
  static const _mainFieldMaxBytes = 128;

  static Future<Uint8List> derive({
    required SecretKey localKey,
    required String ownerUserId,
    required String ownerDeviceId,
    required String peerDeviceId,
    required String callId,
  }) => _derive(
    localKey: localKey,
    purpose: _purpose,
    fields: [ownerUserId, ownerDeviceId, peerDeviceId, callId],
  );

  /// Main-owned call index scope. The separate purpose prevents Source and
  /// Main tokens from matching even when their ordered field values match.
  static Future<Uint8List> deriveMain({
    required SecretKey localKey,
    required String ownerUserId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required String callId,
  }) => _derive(
    localKey: localKey,
    purpose: _mainPurpose,
    fields: [ownerUserId, mainDeviceId, sourceDeviceId, callId],
    mainFieldLimits: true,
  );

  static Future<Uint8List> _derive({
    required SecretKey localKey,
    required String purpose,
    required List<String> fields,
    bool mainFieldLimits = false,
  }) async {
    if (fields.any((field) => field.isEmpty)) {
      throw ArgumentError('Call scope fields must not be empty.');
    }
    if (mainFieldLimits &&
        fields.any((field) => field.length > _mainFieldMaxBytes)) {
      throw ArgumentError('Call scope field is too long.');
    }
    final encodedFields = fields.map(utf8.encode).toList(growable: false);
    if (mainFieldLimits &&
        (encodedFields
                .take(3)
                .any((field) => field.length > _mainFieldMaxBytes) ||
            encodedFields.last.length > 512)) {
      throw ArgumentError('Call scope field is too long.');
    }
    final key = await localKey.extractBytes();
    if (key.length != 32) {
      throw ArgumentError('Local database key must be 32 bytes.');
    }
    final purposeKey = crypto.Hmac(
      crypto.sha256,
      key,
    ).convert(utf8.encode(purpose)).bytes;
    final input = BytesBuilder(copy: false);
    for (final bytes in encodedFields) {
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
