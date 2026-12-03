import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui/watched_apps_screen.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeController implements SettingsController {
  FakeController(this.result);
  WatchedAppsLoadResult result;
  int loads = 0;
  Completer<WatchedAppsLoadResult>? pending;
  int saves = 0;
  Completer<bool>? pendingSave;

  @override
  Future<bool> setPackageSelected(String packageName, bool selected) {
    saves++;
    return pendingSave?.future ?? Future.value(false);
  }

  @override
  Future<WatchedAppsLoadResult> loadWatchedApps() async {
    loads++;
    return pending?.future ?? result;
  }

  @override
  Future<Uint8List?> loadWatchedAppIcon(String packageName) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InstalledApps implements InstalledAppsGateway {
  @override
  Future<List<SettingsInstalledApp>> getInstalledApps() async => const [
    SettingsInstalledApp(
      packageName: 'org.example.selected',
      appName: 'Selected app',
    ),
  ];

  @override
  Future<Uint8List?> getAppIcon(String packageName) async => null;
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'watched_packages_migrated': true,
      'watched_packages': ['org.example.selected'],
    }),
  );

  for (final status in [
    WatchedAppsLoadStatus.unavailable,
    WatchedAppsLoadStatus.failed,
  ]) {
    testWidgets('watched apps displays $status rather than empty list', (
      tester,
    ) async {
      final controller = FakeController(WatchedAppsLoadResult(status));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsControllerProvider.overrideWithValue(controller)],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const WatchedAppsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          status == WatchedAppsLoadStatus.failed
              ? 'Could not load installed apps. Try again.'
              : 'Not available on this device.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SwitchListTile), findsNothing);
      if (status == WatchedAppsLoadStatus.failed) {
        controller.result =
            const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded, [
              SettingsInstalledApp(
                packageName: 'org.example.selected',
                appName: 'Selected app',
              ),
            ]);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(controller.loads, 2);
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
          isTrue,
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getStringList('watched_packages'), [
          'org.example.selected',
        ]);
      }
    });
  }
  testWidgets('loading and installed empty are distinct from search empty', (
    tester,
  ) async {
    final controller = FakeController(
      const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded),
    )..pending = Completer<WatchedAppsLoadResult>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsControllerProvider.overrideWithValue(controller)],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const WatchedAppsScreen(),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    controller.pending!.complete(
      const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded),
    );
    await tester.pumpAndSettle();
    expect(find.text('No installed apps found.'), findsOneWidget);
    expect(find.text('No apps match your search.'), findsNothing);
    expect(find.text('Clear search'), findsNothing);
  });

  for (final language in ['en', 'tr']) {
    testWidgets('$language clear search preserves saved selection', (
      tester,
    ) async {
      final controller = FakeController(
        const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded, [
          SettingsInstalledApp(
            packageName: 'org.example.selected',
            appName: 'Selected app',
          ),
        ]),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsControllerProvider.overrideWithValue(controller)],
          child: MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const WatchedAppsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'missing');
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'en'
              ? 'No apps match your search.'
              : 'Aramanızla eşleşen uygulama yok.',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.liveRegion == true &&
              w.child is Column,
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.text(language == 'en' ? 'Clear search' : 'Aramayı temizle'),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      expect(controller.saves, 0);
      expect(
        (await SharedPreferences.getInstance()).getStringList(
          'watched_packages',
        ),
        ['org.example.selected'],
      );
    });
  }

  testWidgets('search empty and failed save preserve confirmed selection', (
    tester,
  ) async {
    final controller = FakeController(
      const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded, [
        SettingsInstalledApp(
          packageName: 'org.example.selected',
          appName: 'Selected app',
        ),
      ]),
    )..pendingSave = Completer<bool>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsControllerProvider.overrideWithValue(controller)],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const WatchedAppsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No apps match your search.'), findsOneWidget);
    expect(find.text('No installed apps found.'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(controller.saves, 1);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
      isNull,
    );
    controller.pendingSave!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Could not save selection.'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    expect(
      (await SharedPreferences.getInstance()).getStringList('watched_packages'),
      ['org.example.selected'],
    );
    controller.pendingSave = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(controller.saves, 2);
  });

  testWidgets('confirmed toggle updates live selection and persisted choice', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsControllerProvider.overrideWith(
            (ref) => SettingsController(
              ref,
              installedAppsGateway: _InstalledApps(),
              capabilities: const PlatformCapabilities(
                platform: TargetPlatform.android,
                isWeb: false,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const WatchedAppsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    expect(
      (await SharedPreferences.getInstance()).getStringList('watched_packages'),
      isEmpty,
    );
    expect(find.text('Could not save selection.'), findsNothing);
  });
}
