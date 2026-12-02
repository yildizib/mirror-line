import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/facade/settings_gateways.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';
import 'package:mirrorline/features/settings/facade/diagnostics_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';

class LegacyPeer {
  const LegacyPeer(this._peer);
  final Peer _peer;
  String get id => _peer.id;
  String get role => _peer.role;
  String get deviceName => _peer.deviceName;
  String get displayName => _peer.displayName;
  bool get paired => _peer.publicKey.isNotEmpty;
}

class LegacyDiagnostic {
  LegacyDiagnostic(TestRunRecord record)
    : type = record.type.name,
      timestamp = record.timestamp,
      correlationId = record.correlationId,
      delivered = record.delivered,
      code = record.code;
  final String type, correlationId, code;
  final DateTime timestamp;
  final bool delivered;
}

final legacyPeerServiceProvider = Provider<LegacyPeer?>((ref) {
  final peer = ref.watch(peerFacadeProvider);
  return peer == null ? null : LegacyPeer(peer);
});
final legacyPeersServiceProvider = Provider<AsyncValue<List<LegacyPeer>>>(
  (ref) => ref
      .watch(pairedPeersProvider)
      .whenData((peers) => peers.map(LegacyPeer.new).toList()),
);
final legacyDiagnosticsServiceProvider = Provider<List<LegacyDiagnostic>>(
  (ref) =>
      ref.watch(diagnosticsFacadeProvider).map(LegacyDiagnostic.new).toList(),
);
final legacyRecoveryServiceProvider = Provider<String>(
  (ref) => ref.watch(syncRecoveryStateProvider).name,
);
final settingsResetIdentityProvider = Provider<SettingsIdentityGateway>(
  (ref) => const KeyStoreSettingsIdentityGateway(),
);

final legacySettingsServiceProvider = Provider<LegacySettingsService>(
  LegacySettingsService.new,
);

class LegacySettingsService {
  LegacySettingsService(this._ref);
  final Ref _ref;
  Future<void> runDiagnostics() =>
      _ref.read(diagnosticsFacadeProvider.notifier).runTests();
  Future<void> retrySecureStorageAccess() async {
    await _ref.read(syncFacadeProvider.notifier).retrySecureStorageAccess();
  }

  Future<void> deletePeer(LegacyPeer peer) async {
    await _ref.read(peerFacadeProvider.notifier).deletePeer(peer._peer);
    _ref.invalidate(pairedPeersProvider);
    await _ref.read(syncFacadeProvider.notifier).refresh();
  }

  /// Stops LAN before clearing data and propagates the first failure.
  Future<void> resetDevice() async {
    await stopAndClearQueue();
    await _ref.read(localHistoryFacadeProvider).resetForDevice();
    await _ref.read(callFacadeProvider.notifier).removeAll();
    await _ref.read(smsFacadeProvider.notifier).removeAll();
    await _ref.read(notificationFacadeProvider.notifier).removeAll();
    await resetPeer();
    await _ref.read(settingsResetIdentityProvider).clearAll();
    invalidatePeers();
  }

  Future<void> stopAndClearQueue() async {
    await _ref.read(syncFacadeProvider.notifier).stopAll();
    await _ref.read(syncFacadeProvider.notifier).clearQueue();
  }

  Future<void> resetPeer() async {
    await _ref.read(peerFacadeProvider.notifier).reset();
  }

  void invalidatePeers() => _ref.invalidate(pairedPeersProvider);
}
