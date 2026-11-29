import 'dart:convert';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';

class KeyRotationCrypto {
  static String encode(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static List<int> decode(String value, int size) {
    try {
      final bytes = base64Url.decode(base64Url.normalize(value));
      if (bytes.length == size && encode(bytes) == value) return bytes;
    } catch (_) {
      // A single safe error, without reflecting untrusted key/proof material.
    }
    throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
  }

  static List<int> proposalBytes(Map<String, Object?> proposal) {
    const fields = {
      'rotationId',
      'userId',
      'deviceId',
      'previousKeyVersion',
      'nextKeyVersion',
      'signingPublicKey',
      'encryptionPublicKey',
      'reason',
      'protocolVersion',
    };
    if (proposal.keys.toSet().difference(fields).isNotEmpty ||
        proposal.length != fields.length ||
        proposal['protocolVersion'] != 1 ||
        proposal['previousKeyVersion'] is! int ||
        proposal['nextKeyVersion'] is! int ||
        (proposal['previousKeyVersion']! as int) < 1 ||
        proposal['nextKeyVersion'] !=
            (proposal['previousKeyVersion']! as int) + 1 ||
        !{'SCHEDULED', 'MANUAL', 'EMERGENCY'}.contains(proposal['reason'])) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    decode(proposal['signingPublicKey']! as String, 32);
    decode(proposal['encryptionPublicKey']! as String, 32);
    return ProtocolCrypto.keyRotationPayloadBytes(proposal);
  }

  static List<int> acknowledgementBytes({
    required Map<String, Object?> proposal,
    required String peerDeviceId,
    required int peerKeyVersion,
    required bool trustConfirmed,
  }) => ProtocolCrypto.keyRotationPayloadBytes({
    'operation': 'acknowledge',
    'protocolVersion': 1,
    'rotationId': proposal['rotationId'],
    'proposalDigest': encode(
      hashes.sha256.convert(proposalBytes(proposal)).bytes,
    ),
    'userId': proposal['userId'],
    'deviceId': proposal['deviceId'],
    'peerDeviceId': peerDeviceId,
    'peerKeyVersion': peerKeyVersion,
    'nextKeyVersion': proposal['nextKeyVersion'],
    'trustConfirmed': trustConfirmed,
  });

  static Future<String> sign(List<int> seed, List<int> bytes) async => encode(
    (await Ed25519().sign(
      bytes,
      keyPair: await Ed25519().newKeyPairFromSeed(seed),
    )).bytes,
  );

  static Future<bool> verify(
    String publicKey,
    List<int> bytes,
    String signature,
  ) async {
    try {
      return await Ed25519().verify(
        bytes,
        signature: Signature(
          decode(signature, 64),
          publicKey: SimplePublicKey(
            decode(publicKey, 32),
            type: KeyPairType.ed25519,
          ),
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
