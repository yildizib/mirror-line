import 'package:mirrorline/features/sync/ui_service/connection_status_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

String connectionErrorText(
  AppLocalizations l,
  LegacyConnectionError code,
  String? detail,
) => switch (code) {
  LegacyConnectionError.serverStartFailed => l.connErrorServerStartFailed,
  LegacyConnectionError.peerIpUnknown => l.connErrorPeerIpUnknown,
  LegacyConnectionError.connectFailed => l.connErrorConnectFailed,
};
String discoveryDiagnosticCode(LegacyDiscovery state) => switch (state) {
  LegacyDiscovery.idle => 'DISCOVERY_IDLE',
  LegacyDiscovery.tryingStoredIp => 'DISCOVERY_STORED_ADDRESS',
  LegacyDiscovery.tryingKnownNetwork => 'DISCOVERY_KNOWN_NETWORK',
  LegacyDiscovery.scanningSubnet => 'DISCOVERY_SCANNING',
  LegacyDiscovery.connecting => 'DISCOVERY_CONNECTING',
  LegacyDiscovery.connected => 'DISCOVERY_CONNECTED',
  LegacyDiscovery.failed => 'DISCOVERY_FAILED',
};
