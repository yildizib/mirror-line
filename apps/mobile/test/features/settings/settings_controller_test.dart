import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';

class _DeviceIdentity implements DeviceIdentityGateway {
  int reads = 0;

  @override
  Future<String?> getDeviceName() async {
    reads++;
    return 'Synthetic phone';
  }

  @override
  Future<String?> getPublicKey() => throw StateError('Unexpected key read');
}

class _FakeNativeOperations implements SettingsNativeOperations {
  final calls = <String>[];

  @override
  Future<bool> hasKnownAutoStartSettings() async {
    calls.add('hasAutoStart');
    return true;
  }

  @override
  Future<bool> hasKnownBatterySaverSettings() async {
    calls.add('hasBatterySaver');
    return false;
  }

  @override
  Future<PlatformActionResult> openNotificationListenerSettings() async {
    calls.add('openNotifications');
    return PlatformActionResult.opened;
  }

  @override
  Future<PlatformActionResult> openAutoStartSettings() async {
    calls.add('openAutoStart');
    return PlatformActionResult.opened;
  }

  @override
  Future<PlatformActionResult> openBatterySaverSettings() async {
    calls.add('openBatterySaver');
    return PlatformActionResult.opened;
  }
}

class _InstalledApps implements InstalledAppsGateway {
  int calls = 0;
  bool fail = false;

  @override
  Future<List<SettingsInstalledApp>> getInstalledApps() async {
    calls++;
    if (fail) throw StateError('failed');
    return [const SettingsInstalledApp(packageName: 'p', appName: 'App')];
  }

  @override
  Future<Uint8List?> getAppIcon(String packageName) async => null;
}

void main() {
  test(
    'watched app loading distinguishes unsupported, failure and empty success',
    () async {
      final gateway = _InstalledApps();
      // An injected non-Android platform must not call the gateway.
      final unsupportedContainer = ProviderContainer(
        overrides: [
          settingsControllerProvider.overrideWith(
            (ref) => SettingsController(
              ref,
              installedAppsGateway: gateway,
              capabilities: const PlatformCapabilities(
                platform: TargetPlatform.iOS,
                isWeb: false,
              ),
            ),
          ),
        ],
      );
      addTearDown(unsupportedContainer.dispose);
      expect(
        (await unsupportedContainer
                .read(settingsControllerProvider)
                .loadWatchedApps())
            .status,
        WatchedAppsLoadStatus.unavailable,
      );
      expect(gateway.calls, 0);
      final androidContainer = ProviderContainer(
        overrides: [
          settingsControllerProvider.overrideWith(
            (ref) => SettingsController(
              ref,
              installedAppsGateway: gateway,
              capabilities: const PlatformCapabilities(
                platform: TargetPlatform.android,
                isWeb: false,
              ),
            ),
          ),
        ],
      );
      addTearDown(androidContainer.dispose);
      gateway.fail = true;
      expect(
        (await androidContainer
                .read(settingsControllerProvider)
                .loadWatchedApps())
            .status,
        WatchedAppsLoadStatus.failed,
      );
      gateway.fail = false;
      final loaded = await androidContainer
          .read(settingsControllerProvider)
          .loadWatchedApps();
      expect(loaded.status, WatchedAppsLoadStatus.loaded);
      expect(loaded.apps.single.packageName, 'p');
    },
  );
  test('reads only the device name through the injected gateway', () async {
    final identity = _DeviceIdentity();
    final container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(
          (ref) => SettingsController(ref, deviceIdentity: identity),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(
      await container.read(settingsControllerProvider).getDeviceName(),
      'Synthetic phone',
    );
    expect(identity.reads, 1);
  });

  test('routes native Settings operations through the UI controller', () async {
    final native = _FakeNativeOperations();
    final container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(
          (ref) => SettingsController(
            ref,
            native: native,
            capabilities: const PlatformCapabilities(
              platform: TargetPlatform.android,
              isWeb: false,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(settingsControllerProvider);

    expect(await controller.hasKnownAutoStartSettings(), isTrue);
    expect(await controller.hasKnownBatterySaverSettings(), isFalse);
    await controller.openNotificationListenerSettings();
    await controller.openAutoStartSettings();
    await controller.openBatterySaverSettings();

    expect(native.calls, [
      'hasAutoStart',
      'hasBatterySaver',
      'openNotifications',
      'openAutoStart',
    ]);
  });
}
