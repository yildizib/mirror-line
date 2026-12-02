import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';

class _BatteryGateway implements PermissionStatusGateway {
  _BatteryGateway(this.value);

  final PermissionState? value;
  int reads = 0;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    expect(kind, PermissionKind.battery);
    reads++;
    if (value == null) throw StateError('status unavailable');
    return value!;
  }

  @override
  Future<void> requestSourceNotifications() async {}

  @override
  Future<void> requestContacts() async {}

  @override
  Future<void> requestCalls() async {}

  @override
  Future<void> requestSms() async {}

  @override
  Future<void> requestNotifications() async =>
      throw StateError('unexpected request');

  @override
  Future<bool> openSettings() async => throw StateError('unexpected settings');

  @override
  Future<bool> openNotificationAccessSettings() async =>
      throw StateError('unexpected settings');
}

class _Native implements SettingsNativeOperations {
  int availabilityReads = 0;

  @override
  Future<bool> hasKnownAutoStartSettings() async {
    availabilityReads++;
    return true;
  }

  @override
  Future<bool> hasKnownBatterySaverSettings() async => false;

  @override
  Future<PlatformActionResult> openAutoStartSettings() async =>
      throw StateError('unexpected settings');

  @override
  Future<PlatformActionResult> openBatterySaverSettings() async =>
      throw StateError('unexpected settings');

  @override
  Future<PlatformActionResult> openNotificationListenerSettings() async =>
      throw StateError('unexpected settings');
}

void main() {
  Future<ReliabilityStatus> readStatus({
    required TargetPlatform platform,
    required _BatteryGateway battery,
    required _Native native,
  }) async {
    final container = ProviderContainer(
      overrides: [
        permissionStatusFacadeProvider.overrideWithValue(
          PermissionStatusFacade(battery),
        ),
        settingsControllerProvider.overrideWith(
          (ref) => SettingsController(
            ref,
            native: native,
            capabilities: PlatformCapabilities(
              platform: platform,
              isWeb: false,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container.read(reliabilityStatusProvider.future);
  }

  test(
    'Android reads battery and OEM candidate without other permissions',
    () async {
      final battery = _BatteryGateway(PermissionState.denied);
      final native = _Native();
      final status = await readStatus(
        platform: TargetPlatform.android,
        battery: battery,
        native: native,
      );
      expect(status.androidSupported, isTrue);
      expect(status.battery, PermissionState.denied);
      expect(status.autoStartAvailable, isTrue);
      expect(battery.reads, 1);
      expect(native.availabilityReads, 1);
    },
  );

  test('Android battery read failure remains unknown', () async {
    final status = await readStatus(
      platform: TargetPlatform.android,
      battery: _BatteryGateway(null),
      native: _Native(),
    );
    expect(status.battery, PermissionState.unknown);
  });

  test('iOS avoids Android permission and OEM calls', () async {
    final battery = _BatteryGateway(PermissionState.granted);
    final native = _Native();
    final status = await readStatus(
      platform: TargetPlatform.iOS,
      battery: battery,
      native: native,
    );
    expect(status.androidSupported, isFalse);
    expect(status.battery, PermissionState.unavailable);
    expect(status.autoStartAvailable, isFalse);
    expect(battery.reads, 0);
    expect(native.availabilityReads, 0);
  });
}
