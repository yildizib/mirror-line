import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/legacy_sync_service.dart'
    hide LegacyConnectionError, LegacyConnectionStatus, LegacyDiscovery;

enum LegacyConnectionError { serverStartFailed, peerIpUnknown, connectFailed }

enum LegacyDiscovery {
  idle,
  tryingStoredIp,
  tryingKnownNetwork,
  scanningSubnet,
  connecting,
  connected,
  failed,
}

class LegacyConnectionStatus {
  const LegacyConnectionStatus({
    required this.serverRunning,
    required this.connectAttempts,
    required this.lastBeaconAt,
    required this.lastError,
    required this.forceConnectActive,
    required this.discovery,
  });
  final bool serverRunning;
  final int connectAttempts;
  final DateTime? lastBeaconAt;
  final LegacyConnectionError? lastError;
  final bool forceConnectActive;
  final LegacyDiscovery discovery;
}

final connectionStatusProvider = Provider<LegacyConnectionStatus>((ref) {
  final status = ref.watch(legacyConnectionStatusServiceProvider);
  return LegacyConnectionStatus(
    serverRunning: status.serverRunning,
    connectAttempts: status.connectAttempts,
    lastBeaconAt: status.lastBeaconAt,
    lastError: status.lastError == null
        ? null
        : LegacyConnectionError.values.byName(status.lastError!.name),
    forceConnectActive: status.forceConnectActive,
    discovery: LegacyDiscovery.values.byName(status.discovery.name),
  );
});
final legacyConnectedProvider = Provider<bool>(
  (ref) => ref.watch(legacyConnectedServiceProvider),
);
final legacyConnectingProvider = Provider<bool>(
  (ref) => ref.watch(legacyConnectingServiceProvider),
);
final connectionActionsProvider = Provider<ConnectionActions>(
  ConnectionActions.new,
);

class ConnectionActions {
  ConnectionActions(this._ref);
  final Ref _ref;
  Future<void> forceReconnect() =>
      _ref.read(legacySyncServiceProvider).forceReconnect();
}
