import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/canonical_json.dart';

enum EnrollmentRole { main, source }

/// Owns enrollment identity material until the server accepts its proof.
///
/// Widgets receive neither enrollment secrets nor key material. Key pairs are
/// installed in the device vault only after the server has registered them.
class DeviceEnrollmentFacade {
  DeviceEnrollmentFacade(
    this._account, {
    DeviceKeyVault Function(AccountTokenSet tokens)? vaultFor,
    DateTime Function()? clock,
  }) : _vaultFor =
           vaultFor ??
           ((tokens) => DeviceKeyVault(
             userId: tokens.userId,
             deviceId: tokens.deviceId,
           )),
       _clock = clock ?? DateTime.now;

  final AccountSessionFacade _account;
  final DeviceKeyVault Function(AccountTokenSet tokens) _vaultFor;
  final DateTime Function() _clock;

  Future<AccountResult<void>> enroll({
    required DeviceEnrollmentChallenge challenge,
    required EnrollmentRole role,
    required String platform,
    required String appVersion,
    required String displayName,
  }) async {
    final signing = await Ed25519().newKeyPair();
    final encryption = await X25519().newKeyPair();
    final signingPublicKey = await signing.extractPublicKey();
    final encryptionPublicKey = await encryption.extractPublicKey();
    final fields = <String, Object?>{
      'appVersion': appVersion,
      'challenge': challenge.challenge,
      'displayName': displayName,
      'encryptionPublicKey': KeyRotationCrypto.encode(
        encryptionPublicKey.bytes,
      ),
      'platform': platform,
      'purpose': 'mirrorline-device-enrollment-v1',
      'role': role.name.toUpperCase(),
      'signingPublicKey': KeyRotationCrypto.encode(signingPublicKey.bytes),
    };
    final proof = await Ed25519().sign(
      CanonicalJson.utf8Bytes(fields),
      keyPair: signing,
    );
    final result = await _account.enroll(
      DeviceEnrollmentRequest(
        enrollmentToken: challenge.enrollmentToken,
        role: role.name.toUpperCase(),
        platform: platform,
        appVersion: appVersion,
        displayName: displayName,
        signingPublicKey: fields['signingPublicKey']! as String,
        encryptionPublicKey: fields['encryptionPublicKey']! as String,
        proofSignature: base64UrlEncode(proof.bytes).replaceAll('=', ''),
      ),
    );
    if (result is! AccountSuccess<AccountTokenSet>) {
      return AccountFailureResult((result as AccountFailureResult).failure);
    }
    final lease = await _account.leaseFor(result.value);
    try {
      if (lease == null) throw StateError('Enrollment session superseded');
      await _vaultFor(result.value).installRegisteredKeys(
        signing: signing,
        encryption: encryption,
        activatedAt: _clock().toUtc(),
      );
      await _account.completeEnrollment(lease);
      return const AccountSuccess(null);
    } catch (_) {
      // A server-registered identity without its local private keys must never
      // activate in the app. Discard its local session before reporting failure.
      if (lease != null) {
        await _account.clearLocalSessionIfLeaseCurrent(lease);
      }
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.unavailable),
      );
    }
  }
}
