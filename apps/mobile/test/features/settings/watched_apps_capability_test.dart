import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui/watched_apps_screen.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeController implements SettingsController {
  FakeController(this.result);
  WatchedAppsLoadResult result;
  int loads = 0;

  @override
  Future<WatchedAppsLoadResult> loadWatchedApps() async {
    loads++;
    return result;
  }

  @override
  Future<Uint8List?> loadWatchedAppIcon(String packageName) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: WatchedAppsScreen(),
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
}
