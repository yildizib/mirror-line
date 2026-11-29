import 'package:flutter_test/flutter_test.dart';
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
  Future<void> openNotificationListenerSettings() async {
    calls.add('openNotifications');
  }

  @override
  Future<void> openAutoStartSettings() async {
    calls.add('openAutoStart');
  }

  @override
  Future<void> openBatterySaverSettings() async {
    calls.add('openBatterySaver');
  }
}

void main() {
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
          (ref) => SettingsController(ref, native: native),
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
      'openBatterySaver',
    ]);
  });
}
