import 'dart:async';
import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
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

  void expectChoices(
    WidgetTester tester,
    String selected, {
    bool pending = false,
  }) {
    for (final label in ['English', 'Türkçe']) {
      final node = tester
          .getSemantics(find.bySemanticsLabel(label))
          .getSemanticsData();
      expect(node.label, label);
      expect(
        node.flagsCollection.isChecked,
        label == selected ? CheckedState.isTrue : CheckedState.isFalse,
      );
      expect(node.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(
        node.flagsCollection.isEnabled,
        pending ? Tristate.isFalse : Tristate.isTrue,
      );
      expect(node.hasAction(SemanticsAction.tap), !pending);
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
  }

  for (final (initial, selected, target) in [
    ('en', 'English', 'Türkçe'),
    ('tr', 'Türkçe', 'English'),
  ]) {
    testWidgets(
      '$initial choice semantics follow pending, failure and success',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final notifier = _ControlledLocaleNotifier();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [localeProvider.overrideWith((ref) => notifier)],
            child: _TestApp(fallback: Locale(initial)),
          ),
        );
        await tester.pumpAndSettle();
        expectChoices(tester, selected);
        final targetNode = tester.getSemantics(find.bySemanticsLabel(target));
        // The test view's pipeline owns this node; the root pipeline does not.
        // ignore: deprecated_member_use
        tester.binding.pipelineOwner.semanticsOwner!.performAction(
          targetNode.id,
          SemanticsAction.tap,
        );
        await tester.pump();
        expect(notifier.calls, 1);
        expectChoices(tester, selected, pending: true);
        notifier.operation!.complete(false);
        await tester.pumpAndSettle();
        expectChoices(tester, selected);
        await tester.tap(find.text(target));
        await tester.pump();
        expectChoices(tester, selected, pending: true);
        notifier.operation!.complete(true);
        await tester.pumpAndSettle();
        expectChoices(tester, target);
        expect(tester.takeException(), isNull);
        semantics.dispose();
      },
    );

    testWidgets('$initial retry acts only on its original failure', (
      tester,
    ) async {
      final notifier = _ControlledLocaleNotifier();
      final container = ProviderContainer(
        overrides: [localeProvider.overrideWith((ref) => notifier)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _TestApp(fallback: Locale(initial)),
        ),
      );
      await tester.pumpAndSettle();

      LanguageSettingsScreen screen() => tester.widget<LanguageSettingsScreen>(
        find.byType(LanguageSettingsScreen),
      );

      await tester.tap(find.text(target));
      await tester.pump();
      notifier.operation!.complete(false);
      await tester.pumpAndSettle();
      final oldRetry = screen().onRetry!;

      await tester.tap(find.text(selected));
      await tester.pump();
      oldRetry();
      expect(notifier.calls, 2);
      expect(screen().pending, isTrue);
      notifier.operation!.complete(false);
      await tester.pumpAndSettle();
      final currentRetry = screen().onRetry!;
      oldRetry();
      expect(notifier.calls, 2);

      currentRetry();
      await tester.pump();
      expect(notifier.calls, 3);
      notifier.operation!.complete(true);
      await tester.pumpAndSettle();
      expect(screen().onRetry, isNull);
      expect(screen().language, initial);
      oldRetry();
      currentRetry();
      expect(notifier.calls, 3);

      // Even another failure for the same language has its own retry.
      await tester.tap(find.text(selected));
      await tester.pump();
      notifier.operation!.complete(false);
      await tester.pumpAndSettle();
      final lastScreen = screen();
      currentRetry();
      expect(notifier.calls, 4);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _TestApp(fallback: Locale(initial), home: const SizedBox()),
        ),
      );
      await tester.pumpAndSettle();
      lastScreen.onRetry!();
      lastScreen.onChanged(initial);
      expect(notifier.calls, 4);
      expect(tester.takeException(), isNull);
    });
  }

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
