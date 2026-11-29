import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';

void main() {
  for (final role in SettingsRole.values) {
    for (final locale in ['en', 'tr']) {
      testWidgets('$role $locale scrolls in short landscape at 200%', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(640, 320);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SettingsDestination? opened;
        var back = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: Locale(locale),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: RoleSettingsScreen(
              role: role,
              onOpen: (destination) => opened = destination,
              onBack: () => back = true,
            ),
          ),
        );
        final signOut = find.widgetWithText(
          ListTile,
          locale == 'tr' ? 'Çıkış yap' : 'Sign out',
        );
        await tester.ensureVisible(signOut);
        await tester.pumpAndSettle();
        final size = tester.getSize(signOut);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        await tester.tap(signOut);
        expect(opened, SettingsDestination.signOut);
        final backButton = find.widgetWithText(
          TextButton,
          locale == 'tr' ? 'Geri' : 'Back',
        );
        await tester.ensureVisible(backButton);
        await tester.pumpAndSettle();
        final backSize = tester.getSize(backButton);
        expect(backSize.width, greaterThanOrEqualTo(48));
        expect(backSize.height, greaterThanOrEqualTo(48));
        await tester.tap(backButton);
        expect(back, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
