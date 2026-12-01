import 'dart:typed_data';

import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/services/permission_service.dart';
import 'package:mirrorline/core/telephony/installed_apps_channel.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';

class SettingsInstalledApp {
  const SettingsInstalledApp({
    required this.packageName,
    required this.appName,
  });

  final String packageName;
  final String appName;
}

abstract interface class DeviceIdentityGateway {
  Future<String?> getDeviceName();
  Future<String?> getPublicKey();
}

class KeyStoreDeviceIdentityGateway implements DeviceIdentityGateway {
  const KeyStoreDeviceIdentityGateway();

  @override
  Future<String?> getDeviceName() => KeyStore.getSelfDeviceName();

  @override
  Future<String?> getPublicKey() => KeyStore.getDevicePublicKey();
}

abstract interface class PermissionGateway {
  Future<bool> requestNotifications();
  Future<bool> isBatteryOptimizationIgnored();
  Future<PlatformActionResult> requestIgnoreBatteryOptimizations();
  Future<PlatformActionResult> openAppInfoSettings();
}

class SystemPermissionGateway implements PermissionGateway {
  const SystemPermissionGateway();

  @override
  Future<bool> requestNotifications() =>
      PermissionService.requestNotifications();

  @override
  Future<bool> isBatteryOptimizationIgnored() =>
      PermissionService.isBatteryOptimizationIgnored();

  @override
  Future<PlatformActionResult> requestIgnoreBatteryOptimizations() =>
      PermissionService.requestIgnoreBatteryOptimizationsResult();

  @override
  Future<PlatformActionResult> openAppInfoSettings() =>
      PermissionService.openAppInfoSettingsResult();
}

abstract interface class InstalledAppsGateway {
  Future<List<SettingsInstalledApp>> getInstalledApps();
  Future<Uint8List?> getAppIcon(String packageName);
}

class PlatformInstalledAppsGateway implements InstalledAppsGateway {
  const PlatformInstalledAppsGateway();

  @override
  Future<List<SettingsInstalledApp>> getInstalledApps() async {
    final apps = await InstalledAppsChannel.getInstalledAppsOrThrow();
    return apps
        .map(
          (app) => SettingsInstalledApp(
            packageName: app.packageName,
            appName: app.appName,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Uint8List?> getAppIcon(String packageName) =>
      InstalledAppsChannel.getAppIcon(packageName);
}

abstract interface class SettingsIdentityGateway {
  Future<void> clearAll();
}

class KeyStoreSettingsIdentityGateway implements SettingsIdentityGateway {
  const KeyStoreSettingsIdentityGateway();

  @override
  Future<void> clearAll() => KeyStore.clearAll();
}

// Keeps the UI-facing types independent from concrete platform services.
typedef SettingsPeer = Peer;
