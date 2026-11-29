import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

Widget _app(Widget child, Locale locale) => MaterialApp(
  theme: buildMirrorLineTheme(Brightness.light),
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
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
  home: child,
);

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final rect = tester.getRect(target);
  final viewport = tester.getRect(find.byType(Scrollable).first);
  expect(viewport.contains(rect.center), isTrue);
  expect(tester.takeException(), isNull);
}

void _targetSize(WidgetTester tester, Finder target) {
  final size = tester.getSize(target);
  expect(size.width, greaterThanOrEqualTo(48));
  expect(size.height, greaterThanOrEqualTo(48));
}

Future<void> _enter(WidgetTester tester, Finder field, String value) async {
  await _reveal(tester, field);
  await tester.tap(field);
  await tester.pumpAndSettle();
  expect(
    tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .focusNode
        .hasFocus,
    isTrue,
  );
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('welcome content is centered in a tall viewport', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        WelcomeScreen(onSignIn: () {}, onCreateAccount: () {}),
        const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    final heading = find.text('MirrorLine').first;
    final lastAction = find.byType(OutlinedButton);
    final contentMidpoint =
        (tester.getTopLeft(heading).dy + tester.getBottomLeft(lastAction).dy) /
        2;
    final viewport = tester.getRect(find.byType(Scrollable).first);
    expect(
      contentMidpoint,
      closeTo(viewport.center.dy, 2),
      reason:
          'heading=${tester.getRect(heading)}, '
          'lastAction=${tester.getRect(lastAction)}, viewport=$viewport',
    );
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('new password IME navigation ${locale.languageCode}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final submissions = <List<String>>[];
      await tester.pumpWidget(
        _app(
          NewPasswordScreen(
            state: AccountRequestState.idle,
            onSubmit: (password, confirmation) =>
                submissions.add([password, confirmation]),
          ),
          locale,
        ),
      );
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await _enter(tester, fields.first, 'ValidPass123!');
      expect(
        tester.widget<TextField>(fields.first).textInputAction,
        TextInputAction.next,
      );
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      final confirmation = tester.widget<EditableText>(
        find.descendant(of: fields.last, matching: find.byType(EditableText)),
      );
      expect(confirmation.focusNode.hasFocus, isTrue);
      expect(submissions, isEmpty);
      await _reveal(tester, fields.last);
      _targetSize(tester, fields.last);
      await tester.enterText(fields.last, 'ValidPass123!');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(fields.last).textInputAction,
        TextInputAction.done,
      );
      final buttonSubmit = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .onPressed!;
      await tester.testTextInput.receiveAction(TextInputAction.done);
      buttonSubmit();
      await tester.pumpAndSettle();
      expect(submissions, [
        ['ValidPass123!', 'ValidPass123!'],
      ]);
      // A later explicit attempt remains available if the parent is idle.
      buttonSubmit();
      await tester.pump();
      expect(submissions, hasLength(2));
      expect(tester.takeException(), isNull);
    });

    for (final blocked in ['expired', 'loading']) {
      testWidgets(
        'new password Done suppressed when $blocked ${locale.languageCode}',
        (tester) async {
          final submissions = <List<String>>[];
          Widget page({required bool blockedState}) => _app(
            NewPasswordScreen(
              state: blockedState && blocked == 'loading'
                  ? AccountRequestState.submitting
                  : AccountRequestState.idle,
              expired: blockedState && blocked == 'expired',
              onSubmit: (password, confirmation) =>
                  submissions.add([password, confirmation]),
            ),
            locale,
          );
          await tester.pumpWidget(page(blockedState: false));
          final fields = find.byType(TextField);
          await _enter(tester, fields.first, 'ValidPass123!');
          await _enter(tester, fields.last, 'ValidPass123!');
          final previousSubmit = tester
              .widget<TextField>(fields.last)
              .onSubmitted!;
          await tester.pumpWidget(page(blockedState: true));
          await tester.pump();
          expect(
            tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNull,
          );
          // A platform completion may arrive as the screen becomes disabled.
          tester
              .widget<TextField>(fields.last)
              .onSubmitted
              ?.call('ValidPass123!');
          previousSubmit('ValidPass123!');
          await tester.pump();
          expect(submissions, isEmpty);
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final landscape in [false, true]) {
      final variant =
          '${locale.languageCode} ${landscape ? "landscape" : "portrait"}';

      testWidgets('welcome actions remain reachable $variant', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = landscape
            ? const Size(640, 320)
            : const Size(320, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var signIn = 0;
        var create = 0;
        await tester.pumpWidget(
          _app(
            WelcomeScreen(
              onSignIn: () => signIn++,
              onCreateAccount: () => create++,
            ),
            locale,
          ),
        );
        for (final control in [
          find.byType(FilledButton),
          find.byType(OutlinedButton),
        ]) {
          await _reveal(tester, control);
          _targetSize(tester, control);
          await tester.tap(control);
          await tester.pumpAndSettle();
        }
        expect(signIn, 1);
        expect(create, 1);
      });

      for (final screen in [
        'sign-in',
        'registration',
        'reset',
        'new password',
      ]) {
        testWidgets('$screen with keyboard inset $variant', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = landscape
              ? const Size(640, 320)
              : const Size(320, 640);
          tester.view.viewInsets = FakeViewPadding(
            bottom: landscape ? 140 : 280,
          );
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetViewInsets);
          Object? submitted;
          final Widget page;
          switch (screen) {
            case 'sign-in':
              page = SignInScreen(
                viewModel: const SignInViewModel(),
                onSubmit: (email, password) => submitted = [email, password],
                onForgotPassword: () {},
                onCreateAccount: () {},
                onBack: () {},
              );
            case 'registration':
              page = CreateAccountScreen(
                viewModel: const CreateAccountViewModel(),
                onSubmit: (email, password, confirmation, terms) =>
                    submitted = [email, password, confirmation, terms],
                onSignIn: () {},
              );
            case 'reset':
              page = ForgotPasswordScreen(
                state: AccountRequestState.idle,
                onSubmit: (email) => submitted = email,
                onBack: () {},
              );
            default:
              page = NewPasswordScreen(
                state: AccountRequestState.idle,
                onSubmit: (password, confirmation) =>
                    submitted = [password, confirmation],
              );
          }
          await tester.pumpWidget(_app(page, locale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final fields = find.byType(TextField);
          final values = switch (screen) {
            'sign-in' => ['person@example.test', 'ValidPass123!'],
            'registration' => [
              'person@example.test',
              'ValidPass123!',
              'ValidPass123!',
            ],
            'reset' => ['person@example.test'],
            _ => ['ValidPass123!', 'ValidPass123!'],
          };
          expect(fields, findsNWidgets(values.length));
          for (var i = 0; i < values.length; i++) {
            _targetSize(tester, fields.at(i));
            await _enter(tester, fields.at(i), values[i]);
          }
          if (screen == 'registration') {
            final terms = find.byType(CheckboxListTile);
            await _reveal(tester, terms);
            _targetSize(tester, terms);
            await tester.tap(terms);
            await tester.pumpAndSettle();
            expect(tester.widget<CheckboxListTile>(terms).value, isTrue);
          }
          final submit = find.byType(FilledButton);
          await _reveal(tester, submit);
          _targetSize(tester, submit);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(submitted, switch (screen) {
            'sign-in' => ['person@example.test', 'ValidPass123!'],
            'registration' => [
              'person@example.test',
              'ValidPass123!',
              'ValidPass123!',
              true,
            ],
            'reset' => 'person@example.test',
            _ => ['ValidPass123!', 'ValidPass123!'],
          });
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
