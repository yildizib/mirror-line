import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';

final settingsPlatformFacadeProvider = Provider<SettingsNativeOperations>((
  ref,
) {
  return const SettingsPlatformFacade();
});

abstract interface class SettingsNativeOperations {
  Future<bool> hasKnownAutoStartSettings();
  Future<bool> hasKnownBatterySaverSettings();
  Future<PlatformActionResult> openNotificationListenerSettings();
  Future<PlatformActionResult> openAutoStartSettings();
  Future<PlatformActionResult> openBatterySaverSettings();
}

/// Facade boundary around Settings-related native platform operations.
final class SettingsPlatformFacade implements SettingsNativeOperations {
  const SettingsPlatformFacade();

  @override
  Future<bool> hasKnownAutoStartSettings() =>
      TelephonyChannel.hasKnownAutoStartSettings();

  @override
  Future<bool> hasKnownBatterySaverSettings() =>
      TelephonyChannel.hasKnownBatterySaverSettings();

  @override
  Future<PlatformActionResult> openNotificationListenerSettings() =>
      TelephonyChannel.openNotificationListenerSettingsResult();

  @override
  Future<PlatformActionResult> openAutoStartSettings() =>
      TelephonyChannel.openAutoStartSettingsResult();

  @override
  Future<PlatformActionResult> openBatterySaverSettings() =>
      TelephonyChannel.openBatterySaverSettingsResult();
}
