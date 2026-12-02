import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/source_privacy_overview_screen.dart';
import 'package:mirrorline/features/settings/ui/watched_apps_screen.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('privacy and selected apps explain separate consent in $locale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'watched_packages': <String>[]});
      final copy = locale.languageCode == 'tr'
          ? 'Uygulama seçimleri yansıtma için bu telefona kaydedilir. Ayrı ön plan aktarımı prototipinde bir uygulama seçip Başlat’a basman gerekir.'
          : 'App choices are saved on this phone for mirroring. The separate foreground relay prototype requires choosing one app and pressing Start.';
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => SourcePrivacyOverviewScreen(
                onBack: () {},
                onApps: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WatchedAppsScreen(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(copy), findsOneWidget);
      await tester.ensureVisible(
        find.text(
          locale.languageCode == 'tr' ? 'Uygulamaları seç' : 'Choose apps',
        ),
      );
      await tester.tap(
        find.text(
          locale.languageCode == 'tr' ? 'Uygulamaları seç' : 'Choose apps',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(WatchedAppsScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WatchedAppsScreen),
          matching: find.text(copy),
        ),
        findsOneWidget,
      );
    });
  }
}
