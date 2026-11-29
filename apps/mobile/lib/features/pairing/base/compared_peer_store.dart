import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_gateway.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/canonical_json.dart';

/// Persists local human confirmation before the network request. A directory
/// lookup or an unsolicited completed transaction cannot create trust.
class ComparedPeerStore {
  ComparedPeerStore({
    required this._vault,
    required this.userId,
    required this.deviceId,
  });

  final DeviceKeyVault _vault;
  final String userId;
  final String deviceId;

  Future<void> confirm(ServerPairingTransaction transaction) =>
      _vault.exclusive(() async {
        if (!transaction.needsComparison) {
          throw const ServerPairingApiException('PAIRING_STATE_INVALID');
        }
        final evidence = _evidence(transaction);
        final record = await _record();
        final pending = _entries(record, 'pendingPeerComparisons');
        final previous = pending[transaction.pairingId];
        if (previous != null &&
            CanonicalJson.encode(previous) != CanonicalJson.encode(evidence)) {
          throw const ServerPairingApiException('MALFORMED_RESPONSE');
        }
        pending[transaction.pairingId] = evidence;
        record['pendingPeerComparisons'] = pending;
        await _vault.write(record);
      });

  Future<void> discard(String pairingId) => _vault.exclusive(() async {
    final record = await _record();
    final pending = _entries(record, 'pendingPeerComparisons');
    if (pending.remove(pairingId) == null) return;
    record['pendingPeerComparisons'] = pending;
    await _vault.write(record);
  });

  Future<void> observe(ServerPairingTransaction transaction) async {
    if (!transaction.state.isTerminal) return;
    await _vault.exclusive(() async {
      final record = await _record();
      final pending = _entries(record, 'pendingPeerComparisons');
      final evidence = pending[transaction.pairingId];
      if (evidence == null) return;
      if (transaction.state == ServerPairingState.completed) {
        final completed = _evidence(transaction);
        if (CanonicalJson.encode(evidence) != CanonicalJson.encode(completed)) {
          throw const ServerPairingApiException('MALFORMED_RESPONSE');
        }
        final peers = _entries(record, 'comparedPeers');
        peers[completed['peerDeviceId']! as String] = completed;
        record['comparedPeers'] = peers;
      }
      pending.remove(transaction.pairingId);
      record['pendingPeerComparisons'] = pending;
      await _vault.write(record);
    });
  }

  /// Compare the entire locally confirmed transcript, not just the short code.
  Future<void> validatePending(ServerPairingTransaction transaction) =>
      _vault.exclusive(() async {
        final pending = _entries(await _record(), 'pendingPeerComparisons');
        final evidence = pending[transaction.pairingId];
        if (evidence == null ||
            CanonicalJson.encode(evidence) !=
                CanonicalJson.encode(_evidence(transaction))) {
          throw const ServerPairingApiException('MALFORMED_RESPONSE');
        }
      });

  Future<Map<String, ServerPairingRole>> pendingPairings() =>
      _vault.exclusive(() async {
        final record = await _record();
        return _entries(record, 'pendingPeerComparisons').map(
          (id, value) => MapEntry(
            id,
            ServerPairingRole.values.byName(
              (value as Map)['localRole'] as String,
            ),
          ),
        );
      });

  Future<Map<String, Object?>> _record() async =>
      await _vault.read() ??
      (throw const ServerPairingApiException('KEY_RECOVERY_REQUIRED'));

  Map<String, Object?> _entries(Map<String, Object?> record, String field) =>
      Map<String, Object?>.from((record[field] as Map?) ?? {});

  Map<String, Object?> _evidence(ServerPairingTransaction transaction) {
    final transcript = transaction.transcript;
    if (transcript == null ||
        !transcript.isComplete ||
        transcript.pairingId != transaction.pairingId) {
      throw const ServerPairingApiException('MALFORMED_RESPONSE');
    }
    final main = transaction.localRole == ServerPairingRole.main;
    final local = main ? transcript.main : transcript.source;
    final peer = main ? transcript.source : transcript.main;
    if (local.userId != userId || local.deviceId != deviceId) {
      throw const ServerPairingApiException('MALFORMED_RESPONSE');
    }
    return {
      'localRole': transaction.localRole.name,
      'peerDeviceId': peer.deviceId,
      'keyVersion': peer.keyVersion,
      'keyFingerprint': peer.keyFingerprint,
      'transcript': transcript.canonicalFields(),
    };
  }
}
