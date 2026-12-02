import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/service/legacy_settings_service.dart'
    as service;

class LegacySettingsPeer {
  LegacySettingsPeer._(this._peer);
  final service.LegacyPeer _peer;
  String get id => _peer.id;
  String get role => _peer.role;
  String get deviceName => _peer.deviceName;
  String get displayName => _peer.displayName;
  bool get paired => _peer.paired;
}

enum SettingsDiagnosticType { call, sms, notification }

class SettingsDiagnostic {
  SettingsDiagnostic._(service.LegacyDiagnostic value)
    : type = SettingsDiagnosticType.values.byName(value.type),
      timestamp = value.timestamp,
      correlationId = value.correlationId,
      delivered = value.delivered,
      code = value.code;
  final SettingsDiagnosticType type;
  final DateTime timestamp;
  final String correlationId, code;
  final bool delivered;
}

enum SettingsRecovery {
  normal,
  secureStorageAccessCancelled,
  retrying,
  recoveryFailed,
}

final settingsPeerProvider = Provider<LegacySettingsPeer?>((ref) {
  final peer = ref.watch(service.legacyPeerServiceProvider);
  return peer == null ? null : LegacySettingsPeer._(peer);
});
final settingsPeersProvider = Provider<AsyncValue<List<LegacySettingsPeer>>>(
  (ref) => ref
      .watch(service.legacyPeersServiceProvider)
      .whenData((peers) => peers.map(LegacySettingsPeer._).toList()),
);
final settingsDiagnosticsProvider = Provider<List<SettingsDiagnostic>>(
  (ref) => ref
      .watch(service.legacyDiagnosticsServiceProvider)
      .map(SettingsDiagnostic._)
      .toList(),
);
final settingsRecoveryProvider = Provider<SettingsRecovery>(
  (ref) => SettingsRecovery.values.byName(
    ref.watch(service.legacyRecoveryServiceProvider),
  ),
);
final legacySettingsControllerProvider = Provider<LegacySettingsController>(
  LegacySettingsController.new,
);

class LegacySettingsController {
  LegacySettingsController(this._ref);
  final Ref _ref;
  Future<void> runDiagnostics() =>
      _ref.read(service.legacySettingsServiceProvider).runDiagnostics();
  Future<void> retrySecureStorageAccess() => _ref
      .read(service.legacySettingsServiceProvider)
      .retrySecureStorageAccess();
  Future<void> deletePeer(LegacySettingsPeer peer) =>
      _ref.read(service.legacySettingsServiceProvider).deletePeer(peer._peer);
}
