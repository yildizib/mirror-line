import 'package:flutter/foundation.dart';

enum PlatformActionResult { granted, denied, opened, unavailable, failed }

class PlatformCapabilities {
  const PlatformCapabilities({required this.platform, required this.isWeb});

  factory PlatformCapabilities.current() =>
      PlatformCapabilities(platform: defaultTargetPlatform, isWeb: kIsWeb);

  final TargetPlatform platform;
  final bool isWeb;

  bool get supportsAndroidFeatures =>
      !isWeb && platform == TargetPlatform.android;

  /// Permission-handler notification requests, not local notification delivery.
  bool get supportsNotifications =>
      !isWeb &&
      (platform == TargetPlatform.android || platform == TargetPlatform.iOS);
  bool get supportsAppSettings =>
      !isWeb &&
      (platform == TargetPlatform.android || platform == TargetPlatform.iOS);
}
