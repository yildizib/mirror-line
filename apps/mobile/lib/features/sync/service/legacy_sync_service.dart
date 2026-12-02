import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/connection_status_facade.dart'
    as status;
import 'package:mirrorline/features/sync/facade/sync_facade.dart' as sync;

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

final legacyConnectionStatusServiceProvider = Provider<LegacyConnectionStatus>((
  ref,
) {
  final value = ref.watch(status.connectionStatusProvider);
  return LegacyConnectionStatus(
    serverRunning: value.serverRunning,
    connectAttempts: value.connectAttempts,
    lastBeaconAt: value.lastBeaconAt,
    lastError: value.lastErrorCode == null
        ? null
        : LegacyConnectionError.values.byName(value.lastErrorCode!.name),
    forceConnectActive: value.forceConnectActive,
    discovery: LegacyDiscovery.values.byName(value.discoveryState.name),
  );
});
final legacyConnectedServiceProvider = Provider<bool>(
  (ref) => ref.watch(sync.syncFacadeProvider),
);
final legacyConnectingServiceProvider = Provider<bool>(
  (ref) => ref.watch(sync.syncConnectingProvider),
);
final legacySyncServiceProvider = Provider<LegacySyncService>(
  LegacySyncService.new,
);

class LegacySyncService {
  LegacySyncService(this._ref);
  final Ref _ref;
  Future<void> forceReconnect() =>
      _ref.read(sync.syncFacadeProvider.notifier).forceReconnect();
}
