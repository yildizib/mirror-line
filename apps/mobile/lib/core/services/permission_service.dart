import 'package:permission_handler/permission_handler.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';

class PermissionService {
  static final List<Permission> _permissions = [
    Permission.phone,
    Permission.sms,
    Permission.contacts,
    Permission.notification,
  ];

  static Future<bool> requestNotifications() async =>
      await requestNotificationsResult() == PlatformActionResult.granted;

  static Future<PlatformActionResult> requestNotificationsResult({
    PlatformCapabilities? capabilities,
  }) async {
    if (!(capabilities ?? PlatformCapabilities.current())
        .supportsNotifications) {
      return PlatformActionResult.unavailable;
    }
    try {
      return (await Permission.notification.request()).isGranted
          ? PlatformActionResult.granted
          : PlatformActionResult.denied;
    } catch (_) {
      return PlatformActionResult.failed;
    }
  }

  static Future<bool> areAllGranted() async {
    if (!PlatformCapabilities.current().supportsAndroidFeatures) return false;
    final results = await Future.wait(_permissions.map((p) => p.isGranted));
    return results.every((isGranted) => isGranted);
  }

  static Future<bool> isBatteryOptimizationIgnored() async {
    if (!PlatformCapabilities.current().supportsAndroidFeatures) return false;
    try {
      return await Permission.ignoreBatteryOptimizations.isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestIgnoreBatteryOptimizations() async =>
      await requestIgnoreBatteryOptimizationsResult() ==
      PlatformActionResult.granted;

  static Future<PlatformActionResult> requestIgnoreBatteryOptimizationsResult({
    PlatformCapabilities? capabilities,
  }) async {
    if (!(capabilities ?? PlatformCapabilities.current())
        .supportsAndroidFeatures) {
      return PlatformActionResult.unavailable;
    }
    try {
      if (await Permission.ignoreBatteryOptimizations.isGranted) {
        return PlatformActionResult.granted;
      }
      return (await Permission.ignoreBatteryOptimizations.request()).isGranted
          ? PlatformActionResult.granted
          : PlatformActionResult.denied;
    } catch (_) {
      return PlatformActionResult.failed;
    }
  }

  /// Opens this app's system "App info" screen so the user can turn off
  /// Android's "Remove permissions if app isn't used" (unused-app
  /// hibernation, Android 11+; shown as "Uygulama kullanılmıyorsa..." on
  /// Xiaomi HyperOS). There's no programmatic toggle for this -- only a
  /// deep link to the screen it lives on. If left on, Android can silently
  /// revoke this app's SMS/phone permissions and freeze its background
  /// service after a few months without the app being opened directly,
  /// breaking mirroring even though the devices are still paired.
  static Future<bool> openAppInfoSettings() async =>
      await openAppInfoSettingsResult() == PlatformActionResult.opened;

  static Future<PlatformActionResult> openAppInfoSettingsResult({
    PlatformCapabilities? capabilities,
  }) async {
    if (!(capabilities ?? PlatformCapabilities.current())
        .supportsAndroidFeatures) {
      return PlatformActionResult.unavailable;
    }
    try {
      return await openAppSettings()
          ? PlatformActionResult.opened
          : PlatformActionResult.failed;
    } catch (_) {
      return PlatformActionResult.failed;
    }
  }
}
