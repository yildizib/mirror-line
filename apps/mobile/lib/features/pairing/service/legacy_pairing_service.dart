import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/pairing/facade/pairing_facade.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/facade/connection_status_facade.dart'
    as connection;

final legacyPairingServiceProvider = Provider<LegacyPairingService>(
  LegacyPairingService.new,
);

class LegacyPairingIdentity {
  const LegacyPairingIdentity({
    required this.qrData,
    required this.verificationCode,
  });
  final String qrData;
  final String verificationCode;
}

final legacyPairingIdentityProvider = FutureProvider.family
    .autoDispose<LegacyPairingIdentity?, String>((ref, ip) async {
      ref.watch(peerFacadeProvider);
      final identity = await ref
          .read(peerFacadeProvider.notifier)
          .getLocalPairingIdentity(ip: ip);
      if (identity == null || !identity.isReadyForQr) return null;
      return LegacyPairingIdentity(
        qrData: identity.qrData,
        verificationCode: identity.verificationCode,
      );
    });

/// Coordinates the retained LAN pairing facades without exposing transports.
class LegacyPairingService {
  LegacyPairingService(this._ref);
  final Ref _ref;

  Future<void> selectRole(String role) async {
    await _ref.read(peerFacadeProvider.notifier).createPeer(role);
    await _ref.read(syncFacadeProvider.notifier).refresh();
  }

  Future<bool> accept() async {
    final ip = _ref.read(connection.connectionStatusProvider).localIp ?? '';
    final accepted = await _ref
        .read(pairingFacadeProvider.notifier)
        .acceptCurrentRequest(myIp: ip);
    if (!accepted) return false;
    await _ref.read(syncFacadeProvider.notifier).refresh();
    return true;
  }

  Future<void> send({
    required String scannedId,
    required String scannedIp,
    required int scannedPort,
    required String scannedKeyBase64,
    required String scannedDeviceName,
    required String scannedPublicKey,
    required String myIp,
  }) async {
    await _ref
        .read(pairingFacadeProvider.notifier)
        .sendRequest(
          scannedId: scannedId,
          scannedIp: scannedIp,
          scannedPort: scannedPort,
          scannedKeyBase64: scannedKeyBase64,
          scannedDeviceName: scannedDeviceName,
          scannedPublicKey: scannedPublicKey,
          myIp: myIp,
        );
    await _ref.read(syncFacadeProvider.notifier).refresh();
  }
}
