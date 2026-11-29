import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The platform fake exercises the legacy SharedPreferences cache itself.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailingStore extends SharedPreferencesStorePlatform {
  final Map<String, Object> values = {'flutter.app_locale': 'tr'};
  bool throwsOnWrite = false;

  @override
  Future<Map<String, Object>> getAll() async => Map.of(values);

  @override
  Future<bool> clear() async => false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (throwsOnWrite) throw StateError('platform write failed');
    return false;
  }

  @override
  Future<bool> remove(String key) async {
    if (throwsOnWrite) throw StateError('platform remove failed');
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('persists normalized choice and clears the override', () async {
    SharedPreferences.setMockInitialValues({});
    final notifier = LocaleNotifier();
    addTearDown(notifier.dispose);

    expect(await notifier.set(const Locale('en', 'US')), isTrue);
    expect(notifier.state, const Locale('en'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_locale'), 'en');

    final recreated = LocaleNotifier();
    addTearDown(recreated.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(recreated.state, const Locale('en'));

    expect(await notifier.set(null), isTrue);
    expect(notifier.state, isNull);
    expect(prefs.containsKey('app_locale'), isFalse);

    final afterClear = LocaleNotifier();
    addTearDown(afterClear.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(afterClear.state, isNull);
  });

  test(
    'failed platform writes reload cache for a recreated provider',
    () async {
      for (final throwsOnWrite in [false, true]) {
        SharedPreferences.setMockInitialValues({});
        final store = _FailingStore()..throwsOnWrite = throwsOnWrite;
        SharedPreferencesStorePlatform.instance = store;
        final notifier = LocaleNotifier();
        await Future<void>.delayed(Duration.zero);
        expect(notifier.state, const Locale('tr'));
        expect(await notifier.set(const Locale('en')), isFalse);
        expect(notifier.state, const Locale('tr'));
        notifier.dispose();
        final recreated = LocaleNotifier();
        await Future<void>.delayed(Duration.zero);
        expect(recreated.state, const Locale('tr'));
        expect(await recreated.set(null), isFalse);
        recreated.dispose();
        final afterRemove = LocaleNotifier();
        await Future<void>.delayed(Duration.zero);
        expect(afterRemove.state, const Locale('tr'));
        afterRemove.dispose();
      }
      SharedPreferences.setMockInitialValues({});
    },
  );

  test(
    'loads regional values and ignores invalid or unsupported values',
    () async {
      for (final entry in {
        'en-US': const Locale('en'),
        'tr-TR': const Locale('tr'),
        'fr-FR': null,
        'en--US': null,
        '': null,
      }.entries) {
        final notifier = LocaleNotifier(readLocale: () async => entry.key);
        await Future<void>.delayed(Duration.zero);
        expect(notifier.state, entry.value, reason: entry.key);
        notifier.dispose();
      }
    },
  );

  test('unreadable preference falls back to the system locale', () async {
    final notifier = LocaleNotifier(
      readLocale: () async => throw StateError('read failed'),
    );
    addTearDown(notifier.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state, isNull);
    expect(notifier.resolve([const Locale('en', 'GB')]), const Locale('en'));
  });

  test(
    'rejects unsupported choices and preserves state on write errors',
    () async {
      var fail = false;
      final notifier = LocaleNotifier(
        readLocale: () async => null,
        writeLocale: (_) async {
          if (fail) throw StateError('write failed');
          return true;
        },
      );
      addTearDown(notifier.dispose);
      expect(await notifier.set(const Locale('tr')), isTrue);
      expect(await notifier.set(const Locale('fr')), isFalse);
      fail = true;
      expect(await notifier.set(const Locale('en')), isFalse);
      expect(notifier.state, const Locale('tr'));
    },
  );

  test(
    'serializes writes and publishes only after successful persistence',
    () async {
      final first = Completer<bool>();
      final writes = <String?>[];
      final notifier = LocaleNotifier(
        readLocale: () async => null,
        writeLocale: (tag) {
          writes.add(tag);
          return writes.length == 1 ? first.future : Future.value(true);
        },
      );
      addTearDown(notifier.dispose);
      final a = notifier.set(const Locale('en'));
      final b = notifier.set(const Locale('tr'));
      await Future<void>.delayed(Duration.zero);
      expect(writes, ['en']);
      expect(notifier.state, isNull);
      first.complete(false);
      expect(await a, isFalse);
      expect(await b, isTrue);
      expect(writes, ['en', 'tr']);
      expect(notifier.state, const Locale('tr'));
    },
  );

  test(
    'failed write before delayed load restores the persisted choice',
    () async {
      final load = Completer<String?>();
      final notifier = LocaleNotifier(
        readLocale: () => load.future,
        writeLocale: (_) async => false,
      );
      addTearDown(notifier.dispose);
      expect(await notifier.set(const Locale('en')), isFalse);
      load.complete('tr');
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state, const Locale('tr'));
    },
  );

  test('load before failed write waits and then restores the choice', () async {
    final load = Completer<String?>();
    final write = Completer<bool>();
    final notifier = LocaleNotifier(
      readLocale: () => load.future,
      writeLocale: (_) => write.future,
    );
    addTearDown(notifier.dispose);
    final pending = notifier.set(const Locale('en'));
    load.complete('tr');
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state, isNull);
    write.complete(false);
    expect(await pending, isFalse);
    expect(notifier.state, const Locale('tr'));
  });

  test('successful selection cannot be overwritten by an old read', () async {
    final load = Completer<String?>();
    final notifier = LocaleNotifier(
      readLocale: () => load.future,
      writeLocale: (_) async => true,
    );
    addTearDown(notifier.dispose);
    expect(await notifier.set(const Locale('en')), isTrue);
    load.complete('tr');
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state, const Locale('en'));
  });

  test('disposal guards pending reads and writes', () async {
    final load = Completer<String?>();
    final write = Completer<bool>();
    final notifier = LocaleNotifier(
      readLocale: () => load.future,
      writeLocale: (_) => write.future,
    );
    final pending = notifier.set(const Locale('en'));
    await Future<void>.delayed(Duration.zero);
    notifier.dispose();
    load.complete('tr');
    write.complete(true);
    expect(await pending, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(await notifier.set(null), isFalse);
  });

  test('system matching checks all locales before fallback', () {
    expect(
      LocaleNotifier.resolveSystem([
        const Locale('fr'),
        const Locale('en', 'GB'),
      ]),
      const Locale('en'),
    );
    expect(
      LocaleNotifier.resolveSystem([const Locale('fr')]),
      LocaleNotifier.fallback,
    );
  });
}
