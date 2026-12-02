/// Narrow live connection capability used by the legacy pairing handshake.
/// Identity is significant: the same instance identifies ACK/disconnect ownership.
abstract interface class PairingSocket {
  String? get remoteAddress;
  Future<bool> sendMessage(String type, Map<String, dynamic> payload);
}
