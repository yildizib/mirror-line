import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/ui/language_settings_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledLocaleNotifier extends LocaleNotifier {
  Completer<bool>? operation;
  int calls = 0;

  @override
  Future<bool> set(Locale? locale) async {
    calls++;
    final result = await (operation = Completer<bool>()).future;
    if (result && mounted) state = locale;
    return result;
  }
}

class _TestApp extends ConsumerWidget {
  const _TestApp({
    this.home = const LanguageSettingsRoute(),
    this.fallback = const Locale('en'),
  });
  final Widget home;
  final Locale fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    theme: buildMirrorLineTheme(Brightness.light),
    locale: ref.watch(localeProvider) ?? fallback,
    supportedLocales: const [Locale('en'), Locale('tr')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(2)),
      child: child!,
    ),
    home: home,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (locale, back) in [('en', 'Back'), ('tr', 'Geri')]) {
    testWidgets('localized $back returns to the previous route', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: _TestApp(
            fallback: Locale(locale),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LanguageSettingsRoute(),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text(back), findsOneWidget);
      await tester.tap(find.text(back));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(find.byType(LanguageSettingsRoute), findsNothing);
    });
  }

  testWidgets('persists selection and reflects the rendered locale', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: _TestApp()));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'English'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Türkçe'));
    await tester.pumpAndSettle();
    expect(find.text('Dil'), findsOneWidget);
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Türkçe')).selected,
      isTrue,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('app_locale'),
      'tr',
    );
  });

  testWidgets('failure retains selection, retries, and blocks duplicate taps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notifier = _ControlledLocaleNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localeProvider.overrideWith((ref) => notifier)],
        child: const _TestApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Türkçe'));
    await tester.pump();
    await tester.tap(find.text('English'));
    expect(notifier.calls, 1);
    notifier.operation!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save the language preference.'), findsOneWidget);
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'English'))
          .selected,
      isTrue,
    );
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(notifier.calls, 2);
    notifier.operation!.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Dil'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completion after route disposal is harmless', (tester) async {
    final notifier = _ControlledLocaleNotifier();
    final container = ProviderContainer(
      overrides: [localeProvider.overrideWith((ref) => notifier)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const _TestApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Türkçe'));
    await tester.pump();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const _TestApp(home: SizedBox()),
      ),
    );
    notifier.operation!.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
