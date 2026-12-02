import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/home_screen.dart';
import 'package:mirrorline/features/notifications/ui_service/foreground_notification_check_controller.dart';
import 'package:mirrorline/features/pairing/ui/role_selection_screen.dart';
import 'package:mirrorline/features/settings/ui/settings_screen.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _CheckSpy extends ForegroundNotificationCheckController {
  _CheckSpy(super.ref);
  int checks = 0;
  @override
  Future<void> check() async {
    checks++;
  }
}

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    required String locale,
  }) {
    return tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: Locale(locale),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(body: screen),
        ),
      ),
    );
  }

  testWidgets(
    'role choice presents Main and Source responsibilities in both locales',
    (tester) async {
      for (final locale in ['en', 'tr']) {
        await show(tester, const RoleSelectionScreen(), locale: locale);
        expect(find.byType(Card), findsNWidgets(2));
        expect(find.byType(InkWell), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('legacy settings handles no paired device without hiding reset', (
    tester,
  ) async {
    await show(tester, const SettingsScreen(), locale: 'en');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('No device info yet. Select a role.'), findsOneWidget);
    for (var index = 0; index < 8; index++) {
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pump();
    }
    expect(find.byIcon(Icons.delete_forever_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_forever_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Reset Device'), findsWidgets);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
  });

  testWidgets(
    'legacy Main navigation changes destinations without claiming data',
    (tester) async {
      await show(tester, const HomeScreen(), locale: 'tr');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.byIcon(Icons.call_outlined));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.notifications_outlined));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
  for (final locale in ['en', 'tr']) {
    testWidgets(
      'Home opens existing notification check without receiving ($locale)',
      (tester) async {
        late _CheckSpy checker;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              foregroundNotificationCheckControllerProvider.overrideWith(
                (ref) => checker = _CheckSpy(ref),
              ),
            ],
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: Locale(locale),
              supportedLocales: const [Locale('en'), Locale('tr')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        final entry = locale == 'tr'
            ? 'Bildirimlerde yeni etkinlikleri kontrol et'
            : 'Check for new activity in Notifications';
        await tester.tap(find.text(entry));
        await tester.pump();
        final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(nav.selectedIndex, 3);
        expect(
          find.text(
            locale == 'tr'
                ? 'Yeni etkinlikleri kontrol et'
                : 'Check for new activity',
          ),
          findsOneWidget,
        );
        expect(checker.checks, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
