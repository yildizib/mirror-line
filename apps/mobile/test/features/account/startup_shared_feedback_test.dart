import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/startup_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:mirrorline/shared/widgets/approved_feedback.dart';

void main() {
  void noop() {}
  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    String locale = 'en',
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildMirrorLineTheme(Brightness.light),
      locale: Locale(locale),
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
      home: screen,
    ),
  );

  testWidgets(
    'A01 A06 X01–X08 and role navigation variants remain usable at 200%',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final locale in ['tr', 'en']) {
        for (final screen in <Widget>[
          const AccountLaunchScreen(),
          const AccountLaunchScreen(slow: true),
          for (final state in ChangeEmailPresentation.values)
            ChangeRegistrationEmailScreen(
              state: state,
              onSubmit: (_) {},
              onBack: noop,
            ),
          for (final state in EmptyPresentation.values)
            ApprovedPage(
              title: 'X04',
              children: [ApprovedEmptyState(state: state, onAction: noop)],
            ),
          for (final state in FullPageRecoveryState.values)
            FullPageRecoveryScreen(state: state, onRecover: noop),
          for (final state in PersistentNoticeState.values)
            ApprovedPage(
              title: 'X02',
              children: [
                ApprovedPersistentBanner(state: state, onResolve: noop),
              ],
            ),
          for (final role in NavigationRole.values)
            RoleNavigationShell(
              role: role,
              index: 0,
              onDestination: (_) {},
              child: const Placeholder(),
            ),
        ]) {
          await show(tester, screen, locale: locale);
          expect(
            tester.takeException(),
            isNull,
            reason: '$locale ${screen.runtimeType}',
          );
        }
      }
    },
  );

  testWidgets(
    'change email preserves draft, blocks blank submits, and retains errors',
    (tester) async {
      String? submitted;
      Widget screen(ChangeEmailPresentation state) =>
          ChangeRegistrationEmailScreen(
            state: state,
            onSubmit: (value) => submitted = value,
            onBack: noop,
          );
      await show(tester, screen(ChangeEmailPresentation.idle));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'new@example.test');
      await show(tester, screen(ChangeEmailPresentation.alreadyUsed));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'new@example.test',
      );
      expect(
        find.text('An account already exists for this email.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      expect(submitted, 'new@example.test');
      await show(tester, screen(ChangeEmailPresentation.submitting));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'feedback callbacks are discoverable and navigation labels are role-correct',
    (tester) async {
      var calls = 0;
      await show(
        tester,
        ApprovedPage(
          title: 'X04',
          children: [
            ApprovedEmptyState(
              state: EmptyPresentation.sources,
              onAction: () => calls++,
            ),
          ],
        ),
      );
      await tester.ensureVisible(find.text('Add Source Phone'));
      await tester.tap(find.text('Add Source Phone'));
      expect(calls, 1);

      await show(
        tester,
        RoleNavigationShell(
          role: NavigationRole.source,
          index: 1,
          onDestination: (value) => calls += value,
          child: const Placeholder(),
        ),
      );
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('Inbox'), findsNothing);
      await tester.tap(find.text('Settings'));
      expect(calls, 3);
    },
  );
}
