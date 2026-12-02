import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/pairing/facade/pairing_facade.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/pairing_socket.dart';

/// Dispatches the legacy LAN handshake events owned by [PairingFacade].
///
/// Resolve the facade lazily: pairing itself can request work from SyncFacade.
final legacyPairingDispatchProvider = Provider<LegacyPairingDispatch>((ref) {
  return LegacyPairingDispatch(
    onRequest: (payload, {liveRemoteAddress}) => ref
        .read(pairingFacadeProvider.notifier)
        .handleIncomingRequest(payload, liveRemoteAddress: liveRemoteAddress),
    onAck: (payload) =>
        ref.read(pairingFacadeProvider.notifier).handlePairingAck(payload),
    onDisconnected: (socket) => ref
        .read(pairingFacadeProvider.notifier)
        .handleSocketDisconnected(socket),
  );
});

typedef LegacyPairingRequestHandler =
    Future<void> Function(
      Map<String, dynamic> payload, {
      String? liveRemoteAddress,
    });

class LegacyPairingDispatch {
  const LegacyPairingDispatch({
    required this.onRequest,
    required this.onAck,
    required this.onDisconnected,
  });

  final LegacyPairingRequestHandler onRequest;
  final void Function(Map<String, dynamic>) onAck;
  final void Function(PairingSocket) onDisconnected;

  Future<void> request(
    Map<String, dynamic> payload, {
    String? liveRemoteAddress,
  }) => onRequest(payload, liveRemoteAddress: liveRemoteAddress);

  void acknowledge(Map<String, dynamic> payload) => onAck(payload);

  void disconnected(PairingSocket socket) => onDisconnected(socket);
}
