import 'package:flutter/services.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';

class InstalledApp {
  final String packageName;
  final String appName;

  InstalledApp({required this.packageName, required this.appName});
}

/// Reuses the existing single "io.github.yildizib.mirrorline/telephony" channel
/// (see TelephonyChannel) rather than opening a second one -- the native
/// side already routes everything through one MirrorLineChannel singleton.
class InstalledAppsChannel {
  static const MethodChannel _channel = MethodChannel(
    'io.github.yildizib.mirrorline/telephony',
  );

  static Future<List<InstalledApp>> getInstalledApps() async {
    if (!PlatformCapabilities.current().supportsAndroidFeatures) return [];
    try {
      return await getInstalledAppsOrThrow();
    } on MissingPluginException {
      return [];
    } on PlatformException {
      return [];
    }
  }

  static Future<List<InstalledApp>> getInstalledAppsOrThrow({
    PlatformCapabilities? capabilities,
  }) async {
    if (!(capabilities ?? PlatformCapabilities.current())
        .supportsAndroidFeatures) {
      throw UnsupportedError('Installed apps are unavailable');
    }
    final result = await _channel.invokeMethod<List<dynamic>>(
      'getInstalledApps',
    );
    if (result == null) {
      throw PlatformException(
        code: 'installed_apps_invalid_response',
        message: 'Installed app list was unavailable.',
      );
    }
    return result
        .map((entry) => entry as Map<dynamic, dynamic>)
        .map(
          (entry) => InstalledApp(
            packageName: entry['packageName'] as String? ?? '',
            appName: entry['appName'] as String? ?? '',
          ),
        )
        .where((app) => app.packageName.isNotEmpty)
        .toList();
  }

  static Future<Uint8List?> getAppIcon(String packageName) async {
    if (!PlatformCapabilities.current().supportsAndroidFeatures) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('getAppIcon', {
        'packageName': packageName,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
