import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/services/permission_service.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailingSelectionStore extends SharedPreferencesStorePlatform {
  final values = <String, Object>{
    'flutter.watched_packages': <String>['preserved.package'],
    'flutter.watched_packages_migrated': true,
  };
  bool throwsOnWrite = false;

  @override
  Future<Map<String, Object>> getAll() async => Map.of(values);
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (throwsOnWrite) throw StateError('write failed');
    return false;
  }

  @override
  Future<bool> clear() async => false;
  @override
  Future<bool> remove(String key) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.github.yildizib.mirrorline/telephony');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const android = PlatformCapabilities(
    platform: TargetPlatform.android,
    isWeb: false,
  );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('unsupported Android actions never invoke native code', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      fail('unsupported platform called native code');
    });
    for (final platform in TargetPlatform.values.where(
      (p) => p != TargetPlatform.android,
    )) {
      final capabilities = PlatformCapabilities(
        platform: platform,
        isWeb: false,
      );
      expect(
        await TelephonyChannel.openAutoStartSettingsResult(
          capabilities: capabilities,
        ),
        PlatformActionResult.unavailable,
      );
      expect(
        await PermissionService.requestIgnoreBatteryOptimizationsResult(
          capabilities: capabilities,
        ),
        PlatformActionResult.unavailable,
      );
    }
    expect(
      await TelephonyChannel.openAutoStartSettingsResult(
        capabilities: const PlatformCapabilities(
          platform: TargetPlatform.android,
          isWeb: true,
        ),
      ),
      PlatformActionResult.unavailable,
    );
  });

  test(
    'unsupported notification permission request is unavailable without plugin',
    () async {
      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      messenger.setMockMethodCallHandler(permissions, (_) async {
        fail('unsupported platform must not invoke permission_handler');
      });
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
      const mac = PlatformCapabilities(
        platform: TargetPlatform.macOS,
        isWeb: false,
      );
      expect(mac.supportsNotifications, isFalse);
      expect(
        await PermissionService.requestNotificationsResult(capabilities: mac),
        PlatformActionResult.unavailable,
      );
      expect(android.supportsNotifications, isTrue);
      expect(
        const PlatformCapabilities(
          platform: TargetPlatform.iOS,
          isWeb: false,
        ).supportsNotifications,
        isTrue,
      );
    },
  );

  test('native launch false and errors are not success', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    expect(
      await TelephonyChannel.openAutoStartSettingsResult(capabilities: android),
      PlatformActionResult.failed,
    );
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'failed');
    });
    expect(
      await TelephonyChannel.openAutoStartSettingsResult(capabilities: android),
      PlatformActionResult.failed,
    );
  });

  test(
    'failed migration preserves saved selection and remains retryable',
    () async {
      SharedPreferences.setMockInitialValues({});
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (_) async {
        calls++;
        throw PlatformException(code: 'failed');
      });
      final notifier = WatchedAppsNotifier(capabilities: android);
      await expectLater(notifier.load(), throwsStateError);
      final prefs = await SharedPreferences.getInstance();
      expect(calls, greaterThan(0));
      expect(prefs.getStringList('watched_packages'), isNull);
      expect(prefs.getBool('watched_packages_migrated'), isNull);
      notifier.dispose();
    },
  );

  test(
    'failed selection writes preserve durable and recreated state',
    () async {
      for (final throwsOnWrite in [false, true]) {
        SharedPreferences.setMockInitialValues({});
        final store = _FailingSelectionStore()..throwsOnWrite = throwsOnWrite;
        SharedPreferencesStorePlatform.instance = store;
        final notifier = WatchedAppsNotifier(capabilities: android);
        await notifier.load();
        expect(await notifier.setWatched('new.package', true), isFalse);
        expect(notifier.state, {'preserved.package'});
        expect(store.values['flutter.watched_packages'], ['preserved.package']);
        final recreated = WatchedAppsNotifier(capabilities: android);
        await recreated.load();
        expect(recreated.state, {'preserved.package'});
        recreated.dispose();
        notifier.dispose();
      }
      SharedPreferences.setMockInitialValues({});
    },
  );

  test(
    'successful writes preserve other choices and serialize changes',
    () async {
      SharedPreferences.setMockInitialValues({
        'watched_packages': ['preserved.package'],
        'watched_packages_migrated': true,
        'unrelated_data': 'untouched',
      });
      final notifier = WatchedAppsNotifier(capabilities: android);
      final first = notifier.setWatched('first.package', true);
      final second = notifier.setWatched('second.package', true);
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(notifier.state, {
        'preserved.package',
        'first.package',
        'second.package',
      });
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('watched_packages')!.toSet(), notifier.state);
      expect(prefs.getString('unrelated_data'), 'untouched');
      notifier.dispose();
    },
  );

  test('existing selection is preserved without migration', () async {
    SharedPreferences.setMockInitialValues({
      'watched_packages': ['preserved.package'],
    });
    messenger.setMockMethodCallHandler(channel, (_) async {
      fail('must not seed over an existing selection');
    });
    final notifier = WatchedAppsNotifier(capabilities: android);
    await notifier.load();
    final prefs = await SharedPreferences.getInstance();
    expect(notifier.isWatched('preserved.package'), isTrue);
    expect(prefs.getStringList('watched_packages'), ['preserved.package']);
    notifier.dispose();
  });

  test('null list fails safely and a later valid migration succeeds', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    var valid = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getInstalledApps');
      return valid
          ? [
              {'packageName': 'valid.package', 'appName': 'Valid'},
            ]
          : null;
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      (await container.read(settingsControllerProvider).loadWatchedApps())
          .status,
      WatchedAppsLoadStatus.failed,
    );
    final notifier = WatchedAppsNotifier(capabilities: android);
    await expectLater(notifier.load(), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('watched_packages'), isNull);
    expect(prefs.getBool('watched_packages_migrated'), isNull);
    valid = true;
    await notifier.load();
    expect(notifier.isWatched('valid.package'), isTrue);
    expect(prefs.getStringList('watched_packages'), ['valid.package']);
    expect(prefs.getBool('watched_packages_migrated'), isTrue);
    notifier.dispose();
  });

  test('an actual empty native list remains a successful migration', () async {
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(channel, (_) async => <Object>[]);
    final notifier = WatchedAppsNotifier(capabilities: android);
    await notifier.load();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('watched_packages'), isEmpty);
    expect(prefs.getBool('watched_packages_migrated'), isTrue);
    notifier.dispose();
  });
}
