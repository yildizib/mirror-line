import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mirrorline/features/pairing/service/legacy_pairing_service.dart';

final pairingControllerProvider = Provider<PairingController>((ref) {
  return PairingController(ref);
});

class LocalPairingIdentityView {
  const LocalPairingIdentityView({
    required this.qrData,
    required this.verificationCode,
  });
  final String qrData;
  final String verificationCode;
}

final localPairingIdentityProvider = FutureProvider.family
    .autoDispose<LocalPairingIdentityView?, String>((ref, localIp) async {
      final identity = await ref.watch(
        legacyPairingIdentityProvider(localIp).future,
      );
      if (identity == null) return null;
      return LocalPairingIdentityView(
        qrData: identity.qrData,
        verificationCode: identity.verificationCode,
      );
    });

/// Orchestrates the retained legacy LAN pairing operations.
/// The legacy integration tests exercise these facade boundaries.
class PairingController {
  final Ref _ref;

  PairingController(this._ref);

  /// Returns false if there was no live socket to accept on (mirrors the
  /// old inline `socketManager != null` gate) -- the caller combines this
  /// with the facade's post-accept errorCode to know whether pairing
  /// actually succeeded.
  Future<bool> acceptPairingRequest() async {
    return _ref.read(legacyPairingServiceProvider).accept();
  }

  Future<void> sendPairingRequest({
    required String scannedId,
    required String scannedIp,
    required int scannedPort,
    required String scannedKeyBase64,
    required String scannedDeviceName,
    required String scannedPublicKey,
    required String myIp,
  }) async {
    await _ref
        .read(legacyPairingServiceProvider)
        .send(
          scannedId: scannedId,
          scannedIp: scannedIp,
          scannedPort: scannedPort,
          scannedKeyBase64: scannedKeyBase64,
          scannedDeviceName: scannedDeviceName,
          scannedPublicKey: scannedPublicKey,
          myIp: myIp,
        );
  }
}
