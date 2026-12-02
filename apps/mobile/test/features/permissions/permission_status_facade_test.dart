import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:permission_handler/permission_handler.dart' as platform;

class _ThrowingBatteryGateway implements PermissionStatusGateway {
  _ThrowingBatteryGateway([this.expectedKind = PermissionKind.battery]);

  final PermissionKind expectedKind;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    expect(kind, expectedKind);
    throw StateError('battery read failed');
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  const telephony = MethodChannel('io.github.yildizib.mirrorline/telephony');
  const gateway = SystemPermissionStatusGateway();
  const facade = PermissionStatusFacade(gateway);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(permissions, null);
    messenger.setMockMethodCallHandler(telephony, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('maps each Android permission and its actual status', () async {
    final platformStatuses = {
      platform.Permission.notification.value:
          platform.PermissionStatus.granted.index,
      platform.Permission.phone.value: platform.PermissionStatus.denied.index,
      platform.Permission.sms.value:
          platform.PermissionStatus.permanentlyDenied.index,
      platform.Permission.contacts.value:
          platform.PermissionStatus.restricted.index,
      platform.Permission.ignoreBatteryOptimizations.value:
          platform.PermissionStatus.granted.index,
    };
    final calls = <String>[];
    messenger.setMockMethodCallHandler(permissions, (call) async {
      calls.add(call.method);
      expect(call.method, 'checkPermissionStatus');
      return platformStatuses[call.arguments];
    });
    messenger.setMockMethodCallHandler(telephony, (call) async {
      expect(call.method, 'isNotificationListenerEnabled');
      return true;
    });

    expect(await facade.check(false), {
      PermissionKind.notifications: PermissionState.granted,
      PermissionKind.calls: PermissionState.denied,
      PermissionKind.sms: PermissionState.permanentlyDenied,
      PermissionKind.contacts: PermissionState.unknown,
      PermissionKind.battery: PermissionState.granted,
      PermissionKind.appAccess: PermissionState.granted,
    });
    expect(calls, hasLength(5));
  });

  test(
    'batteryStatus queries only battery and preserves unknown failures',
    () async {
      var reads = 0;
      messenger.setMockMethodCallHandler(permissions, (call) async {
        reads++;
        expect(call.method, 'checkPermissionStatus');
        expect(
          call.arguments,
          platform.Permission.ignoreBatteryOptimizations.value,
        );
        return platform.PermissionStatus.denied.index;
      });
      messenger.setMockMethodCallHandler(telephony, (_) async {
        fail('Battery status must not read notification access');
      });

      expect(await facade.batteryStatus(), PermissionState.denied);
      expect(reads, 1);
      expect(
        await PermissionStatusFacade(_ThrowingBatteryGateway()).batteryStatus(),
        PermissionState.unknown,
      );
    },
  );

  test(
    'appAccessStatus reads only listener access and handles errors',
    () async {
      var reads = 0;
      messenger.setMockMethodCallHandler(permissions, (_) async {
        fail('Listener access must not read ordinary permissions');
      });
      messenger.setMockMethodCallHandler(telephony, (call) async {
        reads++;
        expect(call.method, 'isNotificationListenerEnabled');
        return true;
      });

      expect(await facade.appAccessStatus(), PermissionState.granted);
      expect(reads, 1);
      expect(
        await PermissionStatusFacade(
          _ThrowingBatteryGateway(PermissionKind.appAccess),
        ).appAccessStatus(),
        PermissionState.unknown,
      );
    },
  );

  test('platform status errors and listener failures remain unknown', () async {
    messenger.setMockMethodCallHandler(permissions, (_) async {
      throw PlatformException(code: 'status-failed');
    });
    messenger.setMockMethodCallHandler(telephony, (_) async {
      throw PlatformException(code: 'listener-failed');
    });
    expect(await gateway.status(PermissionKind.calls), PermissionState.unknown);
    expect(
      await gateway.status(PermissionKind.appAccess),
      PermissionState.unknown,
    );

    messenger.setMockMethodCallHandler(telephony, (_) async => null);
    expect(
      await gateway.status(PermissionKind.appAccess),
      PermissionState.unknown,
    );
    messenger.setMockMethodCallHandler(telephony, (_) async => false);
    expect(
      await gateway.status(PermissionKind.appAccess),
      PermissionState.denied,
    );
  });

  test(
    'non-Android reports unavailable without calling platform channels',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(permissions, (_) async {
        fail('Must not access Android permissions');
      });
      messenger.setMockMethodCallHandler(telephony, (_) async {
        fail('Must not access Android listener');
      });
      for (final kind in PermissionKind.values) {
        expect(await gateway.status(kind), PermissionState.unavailable);
      }
      await gateway.requestNotifications();
      expect(await facade.requestCalls(), isFalse);
      expect(await facade.requestSms(), isFalse);
      expect(await facade.requestSourceNotifications(), isFalse);
      expect(await facade.requestContacts(), isFalse);
      expect(await gateway.openNotificationAccessSettings(), isFalse);
    },
  );

  test(
    'only explicit notification action requests ordinary notifications',
    () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(permissions, (call) async {
        methods.add(call.method);
        if (call.method == 'checkPermissionStatus') {
          return platform.PermissionStatus.denied.index;
        }
        expect(call.method, 'requestPermissions');
        expect(call.arguments, [platform.Permission.notification.value]);
        return {
          platform.Permission.notification.value:
              platform.PermissionStatus.granted.index,
        };
      });

      expect(await facade.check(true), {
        PermissionKind.notifications: PermissionState.denied,
      });
      expect(methods, ['checkPermissionStatus']);
      await facade.requestNotifications();
      expect(methods, ['checkPermissionStatus', 'requestPermissions']);
    },
  );

  test('native service start checks existing grants and never requests them', () {
    final source = File(
      'android/app/src/main/kotlin/io/github/yildizib/mirrorline/bridge/MirrorLineChannel.kt',
    ).readAsStringSync();
    final start = source.indexOf('private fun ensureAndStart(');
    final end = source.indexOf('private fun startMirrorService(', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final body = source.substring(start, end);
    expect(body, contains('if (hasAllPermissions(context))'));
    expect(body, contains('startMirrorService(context)'));
    expect(source, isNot(contains('requestPermissions(')));
    expect(source, isNot(contains('requestTelephonyPermissions')));
  });

  for (final entry in {
    PermissionKind.calls: platform.Permission.phone,
    PermissionKind.sms: platform.Permission.sms,
    PermissionKind.notifications: platform.Permission.notification,
    PermissionKind.contacts: platform.Permission.contacts,
  }.entries) {
    test('explicit ${entry.key.name} request is isolated and reread', () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(permissions, (call) async {
        methods.add(call.method);
        if (call.method == 'requestPermissions') {
          expect(call.arguments, [entry.value.value]);
          return {entry.value.value: platform.PermissionStatus.denied.index};
        }
        expect(call.method, 'checkPermissionStatus');
        expect(call.arguments, entry.value.value);
        return platform.PermissionStatus.denied.index;
      });
      messenger.setMockMethodCallHandler(telephony, (_) async {
        fail('Permission request must not start the service');
      });
      final completed = switch (entry.key) {
        PermissionKind.calls => await facade.requestCalls(),
        PermissionKind.sms => await facade.requestSms(),
        PermissionKind.notifications =>
          await facade.requestSourceNotifications(),
        PermissionKind.contacts => await facade.requestContacts(),
        _ => false,
      };
      expect(completed, isTrue);
      expect(await gateway.status(entry.key), PermissionState.denied);
      expect(methods, ['requestPermissions', 'checkPermissionStatus']);
    });
  }

  for (final entry in {
    PermissionKind.calls: platform.Permission.phone,
    PermissionKind.sms: platform.Permission.sms,
    PermissionKind.notifications: platform.Permission.notification,
    PermissionKind.contacts: platform.Permission.contacts,
  }.entries) {
    test(
      'Settings ${entry.key.name} acts only on selected permission and rereads',
      () async {
        final methods = <String>[];
        var checked = 0;
        messenger.setMockMethodCallHandler(permissions, (call) async {
          methods.add(call.method);
          if (call.method == 'checkPermissionStatus') {
            expect(call.arguments, entry.value.value);
            return ++checked == 1
                ? platform.PermissionStatus.denied.index
                : platform.PermissionStatus.granted.index;
          }
          expect(call.method, 'requestPermissions');
          expect(call.arguments, [entry.value.value]);
          return {entry.value.value: platform.PermissionStatus.granted.index};
        });
        final result = await facade.requestSource(entry.key);
        expect(result.state, PermissionState.granted);
        expect(result.failed, isFalse);
        expect(methods, [
          'checkPermissionStatus',
          'requestPermissions',
          'checkPermissionStatus',
        ]);
      },
    );
  }

  test(
    'Settings action returns observed denial and unknown on read failure',
    () async {
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'checkPermissionStatus') {
          return platform.PermissionStatus.denied.index;
        }
        return {
          platform.Permission.phone.value:
              platform.PermissionStatus.denied.index,
        };
      });
      final denied = await facade.requestSource(PermissionKind.calls);
      expect(denied.state, PermissionState.denied);
      expect(denied.failed, isFalse);
      messenger.setMockMethodCallHandler(
        permissions,
        (_) async => throw PlatformException(code: 'failed'),
      );
      expect(
        (await facade.requestSource(PermissionKind.calls)).state,
        PermissionState.unknown,
      );
    },
  );

  test('Settings request and Settings launch failures are reported', () async {
    var permanent = false;
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'checkPermissionStatus') {
        return permanent
            ? platform.PermissionStatus.permanentlyDenied.index
            : platform.PermissionStatus.denied.index;
      }
      throw PlatformException(code: 'failed');
    });
    final request = await facade.requestSource(PermissionKind.calls);
    expect(request.state, PermissionState.unknown);
    expect(request.failed, isTrue);
    permanent = true;
    final settings = await facade.requestSource(PermissionKind.calls);
    expect(settings.state, PermissionState.permanentlyDenied);
    expect(settings.failed, isTrue);
    expect(settings.openedSettings, isFalse);
  });

  test(
    'Settings action opens app settings only for permanent denial',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(permissions, (call) async {
        calls.add(call.method);
        if (call.method == 'checkPermissionStatus') {
          return platform.PermissionStatus.permanentlyDenied.index;
        }
        expect(call.method, 'openAppSettings');
        return true;
      });
      final result = await facade.requestSource(PermissionKind.calls);
      expect(result.state, PermissionState.permanentlyDenied);
      expect(result.openedSettings, isTrue);
      expect(calls, ['checkPermissionStatus', 'openAppSettings']);
    },
  );

  test('Settings does not request unsupported or unknown states', () async {
    messenger.setMockMethodCallHandler(permissions, (call) async {
      expect(call.method, 'checkPermissionStatus');
      return platform.PermissionStatus.restricted.index;
    });
    expect(
      (await facade.requestSource(PermissionKind.contacts)).state,
      PermissionState.unknown,
    );
    expect(
      (await facade.requestSource(PermissionKind.appAccess)).state,
      PermissionState.unavailable,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(
      (await facade.requestSource(PermissionKind.calls)).state,
      PermissionState.unavailable,
    );
  });

  test('source request failure is safe and does not start service', () async {
    messenger.setMockMethodCallHandler(permissions, (_) async {
      throw PlatformException(code: 'request-failed');
    });
    messenger.setMockMethodCallHandler(telephony, (_) async {
      fail('Service must not start after a failed request');
    });
    expect(await facade.requestCalls(), isFalse);
    expect(await facade.requestSms(), isFalse);
    expect(await facade.requestSourceNotifications(), isFalse);
    expect(await facade.requestContacts(), isFalse);
  });

  test(
    'settings failures are safe and listener settings are user directed',
    () async {
      messenger.setMockMethodCallHandler(permissions, (call) async {
        expect(call.method, 'openAppSettings');
        throw PlatformException(code: 'settings-failed');
      });
      expect(await facade.openSettings(), isFalse);

      messenger.setMockMethodCallHandler(telephony, (call) async {
        expect(call.method, 'openNotificationListenerSettings');
        throw PlatformException(code: 'settings-failed');
      });
      expect(await facade.openNotificationAccessSettings(), isFalse);
      messenger.setMockMethodCallHandler(telephony, (call) async => false);
      expect(await facade.openNotificationAccessSettings(), isFalse);
      messenger.setMockMethodCallHandler(telephony, (call) async {
        expect(call.method, 'openNotificationListenerSettings');
        return true;
      });
      expect(await facade.openNotificationAccessSettings(), isTrue);
    },
  );
}
