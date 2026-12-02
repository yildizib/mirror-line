import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/source_privacy_overview_screen.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/foreground_notification_relay_route.dart';
import 'package:mirrorline/features/settings/ui/watched_apps_screen.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Apps implements InstalledAppsGateway {
  @override
  Future<List<SettingsInstalledApp>> getInstalledApps() async => const [
    SettingsInstalledApp(packageName: 'org.example.alpha', appName: 'Alpha'),
    SettingsInstalledApp(packageName: 'org.example.beta', appName: 'Beta'),
  ];
  @override
  Future<Uint8List?> getAppIcon(String packageName) async => null;
}

class FlakyApps implements InstalledAppsGateway {
  int reads = 0;
  @override
  Future<List<SettingsInstalledApp>> getInstalledApps() async {
    if (reads++ == 0) throw StateError('unavailable');
    return const [
      SettingsInstalledApp(packageName: 'org.example.alpha', appName: 'Alpha'),
    ];
  }

  @override
  Future<Uint8List?> getAppIcon(String packageName) async => null;
}

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('installed apps failure can be retried in $locale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'watched_packages_migrated': true,
        'watched_packages': <String>[],
      });
      final apps = FlakyApps();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsControllerProvider.overrideWith(
              (ref) => SettingsController(
                ref,
                installedAppsGateway: apps,
                capabilities: const PlatformCapabilities(
                  platform: TargetPlatform.android,
                  isWeb: false,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            locale: locale,
            theme: buildMirrorLineTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const WatchedAppsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNothing);
      await tester.tap(
        find.text(locale.languageCode == 'tr' ? 'Tekrar dene' : 'Retry'),
      );
      await tester.pumpAndSettle();
      expect(apps.reads, 2);
      expect(find.text('Alpha'), findsOneWidget);
    });

    testWidgets('Source privacy selection does not start relay in $locale', (
      tester,
    ) async {
      final tr = locale.languageCode == 'tr';
      SharedPreferences.setMockInitialValues({
        'watched_packages_migrated': true,
        'watched_packages': <String>[],
      });
      final container = ProviderContainer(
        overrides: [
          settingsControllerProvider.overrideWith(
            (ref) => SettingsController(
              ref,
              installedAppsGateway: Apps(),
              capabilities: const PlatformCapabilities(
                platform: TargetPlatform.android,
                isWeb: false,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: locale,
            theme: buildMirrorLineTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => RoleSettingsScreen(
                role: SettingsRole.source,
                onOpen: (destination) {
                  if (destination != SettingsDestination.sourcePrivacy) return;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (privacyContext) => SourcePrivacyOverviewScreen(
                        onBack: () => Navigator.of(privacyContext).pop(),
                        onApps: () => Navigator.of(privacyContext).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const WatchedAppsScreen(),
                          ),
                        ),
                        onForegroundRelay: () =>
                            Navigator.of(privacyContext).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const ForegroundNotificationRelayRoute(),
                              ),
                            ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      final privacy = find.text(tr ? 'Gizlilik' : 'Privacy');
      await tester.ensureVisible(privacy);
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      final choose = find.text(tr ? 'Uygulamaları seç' : 'Choose apps');
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.byType(WatchedAppsScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'alpha');
      await tester.pumpAndSettle();
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsNothing);
      await tester.enterText(find.byType(TextField), 'missing');
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr
              ? 'Aramanızla eşleşen uygulama yok.'
              : 'No apps match your search.',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'alpha');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      expect(
        (await SharedPreferences.getInstance()).getStringList(
          'watched_packages',
        ),
        ['org.example.alpha'],
      );
      expect(
        container.read(foregroundNotificationConsentProvider).active,
        isFalse,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SourcePrivacyOverviewScreen), findsOneWidget);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .first
            .value,
        isTrue,
      );
      expect(
        container.read(foregroundNotificationConsentProvider).active,
        isFalse,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SourcePrivacyOverviewScreen), findsOneWidget);
      final relayTitle = find.text(
        tr
            ? 'Ön plan bildirim aktarımı prototipi'
            : 'Foreground notification relay prototype',
      );
      await tester.ensureVisible(relayTitle);
      final relayRow = find.ancestor(
        of: relayTitle,
        matching: find.byType(ApprovedRow),
      );
      await tester.tap(
        find.descendant(of: relayRow, matching: find.text(tr ? 'Aç' : 'Open')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ForegroundNotificationRelayRoute), findsOneWidget);
      expect(
        find.text(tr ? 'Ön plan aktarımını başlat' : 'Start foreground relay'),
        findsOneWidget,
      );
      expect(
        container.read(foregroundNotificationConsentProvider).active,
        isFalse,
      );
    });
  }
}
