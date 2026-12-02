import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';

import 'dart:typed_data';

import 'package:mirrorline/core/platform/platform_capabilities.dart';
import 'package:mirrorline/features/settings/facade/settings_gateways.dart';
import 'package:mirrorline/features/settings/facade/settings_platform_facade.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/facade/local_storage_facade.dart';
import 'package:mirrorline/features/settings/service/foreground_relay_service.dart';
import 'package:mirrorline/features/settings/service/legacy_settings_service.dart';

export 'package:mirrorline/features/settings/facade/settings_platform_facade.dart'
    show SettingsNativeOperations;
export 'package:mirrorline/features/settings/facade/settings_gateways.dart';
export 'package:mirrorline/core/platform/platform_capabilities.dart'
    show PlatformCapabilities, PlatformActionResult;

final selectedPackagesProvider = Provider<Set<String>>((ref) {
  return ref.watch(selectedPackagesServiceProvider);
});

final selectedPackagesReadyProvider = FutureProvider<void>((ref) async {
  await ref.read(selectedPackagesActionsServiceProvider).load();
});

final settingsControllerProvider = Provider<SettingsController>((ref) {
  return SettingsController(
    ref,
    native: ref.read(settingsPlatformFacadeProvider),
  );
});

class ReliabilityStatus {
  const ReliabilityStatus({
    required this.battery,
    required this.autoStartAvailable,
    required this.androidSupported,
  });
  final PermissionState battery;
  final bool autoStartAvailable;
  final bool androidSupported;
}

final reliabilityStatusProvider = FutureProvider.autoDispose<ReliabilityStatus>(
  (ref) async {
    final controller = ref.read(settingsControllerProvider);
    if (!controller.batteryOptimization) {
      return const ReliabilityStatus(
        battery: PermissionState.unavailable,
        autoStartAvailable: false,
        androidSupported: false,
      );
    }
    final battery = await ref
        .read(permissionStatusFacadeProvider)
        .batteryStatus();
    final available = await controller.hasKnownAutoStartSettings();
    return ReliabilityStatus(
      battery: battery,
      autoStartAvailable: available,
      androidSupported: true,
    );
  },
);

typedef SettingsActionResult = PlatformActionResult;

enum WatchedAppsLoadStatus { loaded, unavailable, failed }

class WatchedAppsLoadResult {
  const WatchedAppsLoadResult(this.status, [this.apps = const []]);
  final WatchedAppsLoadStatus status;
  final List<SettingsInstalledApp> apps;
}

/// Prevents a history route from acting after its account session changes.
class HistorySessionGuard {
  HistorySessionGuard(this._ref, this._account)
    : _generation = _account.accountGeneration;
  final Ref _ref;
  final AccountController _account;
  final int _generation;
  bool get current =>
      identical(_ref.read(accountControllerProvider), _account) &&
      _account.accountGeneration == _generation;
  Stream<int> get transitions => _account.accountTransitions;
}

/// Orchestrates settings actions through their facades.
class SettingsController {
  final Ref _ref;
  final SettingsNativeOperations _native;
  final DeviceIdentityGateway _deviceIdentity;
  final PermissionGateway _permissions;
  final InstalledAppsGateway _installedApps;
  final PlatformCapabilities _capabilities;
  bool _batterySaverAvailable = false;

  SettingsController(
    this._ref, {
    SettingsNativeOperations? native,
    DeviceIdentityGateway? deviceIdentity,
    PermissionGateway? permissions,
    InstalledAppsGateway? installedAppsGateway,
    PlatformCapabilities? capabilities,
  }) : _native = native ?? const SettingsPlatformFacade(),
       _deviceIdentity =
           deviceIdentity ?? const KeyStoreDeviceIdentityGateway(),
       _permissions = permissions ?? const SystemPermissionGateway(),
       _installedApps =
           installedAppsGateway ?? const PlatformInstalledAppsGateway(),
       _capabilities = capabilities ?? PlatformCapabilities.current();

  bool get notifications => _capabilities.supportsNotifications;
  bool get batteryOptimization => _capabilities.supportsAndroidFeatures;
  bool get notificationAccess => _capabilities.supportsAndroidFeatures;
  bool get installedApps => _capabilities.supportsAndroidFeatures;
  bool get appInfoSettings => _capabilities.supportsAndroidFeatures;
  bool get autoStartSettings => _capabilities.supportsAndroidFeatures;
  bool get batterySaverSettings =>
      _capabilities.supportsAndroidFeatures && _batterySaverAvailable;

  Future<bool> setPackageSelected(String packageName, bool selected) => _ref
      .read(selectedPackagesActionsServiceProvider)
      .setSelected(packageName, selected);

  Future<WatchedAppsLoadResult> loadWatchedApps() async {
    if (!installedApps) {
      return const WatchedAppsLoadResult(WatchedAppsLoadStatus.unavailable);
    }
    try {
      return WatchedAppsLoadResult(
        WatchedAppsLoadStatus.loaded,
        await _installedApps.getInstalledApps(),
      );
    } catch (_) {
      return const WatchedAppsLoadResult(WatchedAppsLoadStatus.failed);
    }
  }

  Future<Uint8List?> loadWatchedAppIcon(String packageName) async {
    if (!installedApps) return null;
    try {
      return await _installedApps.getAppIcon(packageName);
    } catch (_) {
      return null;
    }
  }

  Future<String?> getDeviceName() => _deviceIdentity.getDeviceName();

  Future<void> retrySecureStorageAccess() =>
      _ref.read(legacySettingsServiceProvider).retrySecureStorageAccess();

  Future<bool> isBatteryOptimizationIgnored() =>
      _permissions.isBatteryOptimizationIgnored();

  Future<SettingsActionResult> requestIgnoreBatteryOptimizations() =>
      !batteryOptimization
      ? Future.value(SettingsActionResult.unavailable)
      : _permissions.requestIgnoreBatteryOptimizations();

  Future<SettingsActionResult> openAppInfoSettings() => !appInfoSettings
      ? Future.value(SettingsActionResult.unavailable)
      : _permissions.openAppInfoSettings();

  Future<bool> hasKnownAutoStartSettings() =>
      _native.hasKnownAutoStartSettings();

  Future<bool> hasKnownBatterySaverSettings() async {
    if (!_capabilities.supportsAndroidFeatures) return false;
    try {
      _batterySaverAvailable = await _native.hasKnownBatterySaverSettings();
    } catch (_) {
      _batterySaverAvailable = false;
    }
    return _batterySaverAvailable;
  }

  Future<SettingsActionResult> openNotificationListenerSettings() =>
      !notificationAccess
      ? Future.value(SettingsActionResult.unavailable)
      : _native.openNotificationListenerSettings();

  Future<SettingsActionResult> openAutoStartSettings() => !autoStartSettings
      ? Future.value(SettingsActionResult.unavailable)
      : _native.openAutoStartSettings();

  Future<SettingsActionResult> openBatterySaverSettings() =>
      !batterySaverSettings
      ? Future.value(SettingsActionResult.unavailable)
      : _native.openBatterySaverSettings();

  Future<int> getLocalDatabaseStorageBytes() =>
      _ref.read(localStorageFacadeProvider).getDatabaseStorageBytes();

  HistorySessionGuard captureHistorySession() =>
      HistorySessionGuard(_ref, _ref.read(accountControllerProvider));

  Future<int> historyDays() => _ref.read(localHistoryFacadeProvider).days();

  Future<int> historyRecordCount() =>
      _ref.read(localHistoryFacadeProvider).recordCount();

  Future<void> setHistoryDays(int value) =>
      _ref.read(localHistoryFacadeProvider).selectDays(value);

  Future<void> clearHistory() => _ref.read(localHistoryFacadeProvider).clear();

  /// Full device reset: a real fresh start, not just unpair. Stops
  /// networking and clears the offline queue, wipes all call / SMS /
  /// notification history, drops the peer record, and finally clears
  /// this device's own Ed25519 keypair + self identity (KeyStore.clearAll)
  /// so the next pairing generates a brand new QR with a new keypair.
  ///
  /// Order matters: stop networking and clear the queue before wiping
  /// state, same reasoning as the old inline code -- resetting first
  /// could let a stray in-flight connect attempt race the peer record
  /// being wiped.
  Future<void> resetDevice() =>
      _ref.read(legacySettingsServiceProvider).resetDevice();
}
