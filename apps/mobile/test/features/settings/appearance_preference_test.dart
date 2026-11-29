import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/base/appearance_preference_store.dart';
import 'package:mirrorline/features/settings/facade/appearance_preference_facade.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The platform interface is a transitive dependency of shared_preferences.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _Store extends AppearancePreferenceStore {
  String? value;
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<String?> read() async {
    if (failRead) throw StateError('read');
    return value;
  }

  @override
  Future<void> write(String value) async {
    if (failWrite) throw StateError('write');
    this.value = value;
  }
}

class _AsyncPreferences implements SharedPreferencesAsync {
  final values = <String, String>{};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Facade extends AppearancePreferenceFacade {
  final load = Completer<ThemeMode>();
  final writes = <ThemeMode>[];
  final results = <Completer<bool>>[];

  @override
  Future<ThemeMode> read() => load.future;

  @override
  Future<bool> write(ThemeMode mode) {
    writes.add(mode);
    final result = Completer<bool>();
    results.add(result);
    return result.future;
  }
}

class _Notifier extends AppearanceModeNotifier {
  _Notifier(super.facade);

  ThemeMode get current => state;
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'facade stores each mode and handles absent, invalid and failed reads',
    () async {
      final store = _Store();
      final facade = AppearancePreferenceFacade(store: store);
      expect(await facade.read(), ThemeMode.system);
      store.value = 'invalid';
      expect(await facade.read(), ThemeMode.system);
      for (final mode in ThemeMode.values) {
        expect(await facade.write(mode), isTrue);
        expect(store.value, mode.name);
        expect(await facade.read(), mode);
      }
      store.failWrite = true;
      expect(await facade.write(ThemeMode.light), isFalse);
      store.failWrite = false;
      expect(await facade.read(), ThemeMode.dark);
      store.failRead = true;
      expect(await facade.read(), ThemeMode.system);
    },
  );

  test('store persists using the async preferences API', () async {
    final preferences = _AsyncPreferences();
    final store = AppearancePreferenceStore(preferences: preferences);
    await store.write('dark');
    expect(preferences.values[AppearancePreferenceStore.key], 'dark');
    expect(
      await AppearancePreferenceStore(preferences: preferences).read(),
      'dark',
    );
  });

  test(
    'default store uses the registered async preferences platform',
    () async {
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      final facade = AppearancePreferenceFacade();
      expect(await facade.read(), ThemeMode.system);
      expect(await facade.write(ThemeMode.dark), isTrue);
      expect(await AppearancePreferenceFacade().read(), ThemeMode.dark);
    },
  );

  test('fresh facade and notifier restore a persisted selection', () async {
    final preferences = _AsyncPreferences();
    AppearancePreferenceFacade facade() => AppearancePreferenceFacade(
      store: AppearancePreferenceStore(preferences: preferences),
    );

    final original = _Notifier(facade());
    await _flush();
    expect(await original.set(ThemeMode.dark), isTrue);
    original.dispose();

    final restored = _Notifier(facade());
    addTearDown(restored.dispose);
    expect(restored.current, ThemeMode.system);
    await _flush();
    expect(restored.current, ThemeMode.dark);
  });

  test('serializes writes and ignores a stale initial read', () async {
    final facade = _Facade();
    final notifier = _Notifier(facade);
    addTearDown(notifier.dispose);
    final first = notifier.set(ThemeMode.light);
    final second = notifier.set(ThemeMode.dark);
    await _flush();
    expect(facade.writes, [ThemeMode.light]);
    facade.load.complete(ThemeMode.system);
    await _flush();
    expect(notifier.current, ThemeMode.system);
    facade.results.first.complete(true);
    expect(await first, isTrue);
    await _flush();
    expect(notifier.current, ThemeMode.light);
    expect(facade.writes, [ThemeMode.light, ThemeMode.dark]);
    facade.results.last.complete(true);
    expect(await second, isTrue);
    expect(notifier.current, ThemeMode.dark);
  });

  test('failed writes restore loaded value and allow retries', () async {
    final facade = _Facade();
    final notifier = _Notifier(facade);
    addTearDown(notifier.dispose);
    final first = notifier.set(ThemeMode.light);
    facade.load.complete(ThemeMode.dark);
    await _flush();
    expect(notifier.current, ThemeMode.system);
    facade.results.first.completeError(StateError('failure'));
    expect(await first, isFalse);
    expect(notifier.current, ThemeMode.dark);
    final retry = notifier.set(ThemeMode.light);
    await _flush();
    facade.results.last.complete(true);
    expect(await retry, isTrue);
    expect(notifier.current, ThemeMode.light);
  });

  test(
    'failed write before late load publishes the saved preference',
    () async {
      final facade = _Facade();
      final notifier = _Notifier(facade);
      addTearDown(notifier.dispose);
      final result = notifier.set(ThemeMode.light);
      await _flush();
      facade.results.single.complete(false);
      expect(await result, isFalse);
      expect(notifier.current, ThemeMode.system);
      facade.load.complete(ThemeMode.dark);
      await _flush();
      expect(notifier.current, ThemeMode.dark);
    },
  );

  test(
    'failed write retains an earlier successfully saved selection',
    () async {
      final facade = _Facade();
      final notifier = _Notifier(facade);
      addTearDown(notifier.dispose);
      final first = notifier.set(ThemeMode.light);
      await _flush();
      facade.results.first.complete(true);
      expect(await first, isTrue);
      final second = notifier.set(ThemeMode.dark);
      await _flush();
      facade.results.last.complete(false);
      expect(await second, isFalse);
      facade.load.complete(ThemeMode.system);
      await _flush();
      expect(notifier.current, ThemeMode.light);
    },
  );

  test('dispose prevents queued writes and late state publication', () async {
    final facade = _Facade();
    final notifier = AppearanceModeNotifier(facade);
    final first = notifier.set(ThemeMode.light);
    final second = notifier.set(ThemeMode.dark);
    await _flush();
    notifier.dispose();
    facade.load.complete(ThemeMode.dark);
    facade.results.first.complete(true);
    expect(await first, isTrue);
    expect(await second, isFalse);
    expect(facade.writes, [ThemeMode.light]);
    expect(await notifier.set(ThemeMode.system), isFalse);
  });

  test('provider allows facade overrides', () async {
    final facade = _Facade();
    final container = ProviderContainer(
      overrides: [appearancePreferenceFacadeProvider.overrideWithValue(facade)],
    );
    addTearDown(container.dispose);
    expect(container.read(appearanceModeProvider), ThemeMode.system);
    facade.load.complete(ThemeMode.dark);
    await _flush();
    expect(container.read(appearanceModeProvider), ThemeMode.dark);
  });
}
