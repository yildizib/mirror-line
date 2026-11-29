import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Account implements AccountController {
  final reset = Completer<AccountResult<void>>();
  final registration = Completer<AccountResult<AccountRegistration>>();
  final signIn = Completer<AccountResult<LoginOutcome>>();
  final resetEmails = <String>[];
  final registrations = <AccountCredentials>[];
  int signIns = 0;

  @override
  Future<AccountResult<void>> requestPasswordReset(String email) {
    resetEmails.add(email);
    return reset.future;
  }

  @override
  Future<AccountResult<AccountRegistration>> register(
    AccountCredentials credentials,
  ) {
    registrations.add(credentials);
    return registration.future;
  }

  @override
  Future<AccountResult<LoginOutcome>> login(
    AccountCredentials credentials, {
    String? deviceId,
  }) {
    signIns++;
    return signIn.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AppLocalizations> _show(
  WidgetTester tester,
  _Account account,
  Locale locale, {
  bool signIn = true,
}) async {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [accountControllerProvider.overrideWithValue(account)],
      child: MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        locale: locale,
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
        home: const PrimaryAppShell(),
      ),
    ),
  );
  final l = AppLocalizations.of(tester.element(find.byType(WelcomeScreen)));
  if (signIn) {
    await _tap(tester, find.widgetWithText(FilledButton, l.authSignIn));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
  }
  return l;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _openRegistration(WidgetTester tester, AppLocalizations l) async {
  await _tap(tester, find.widgetWithText(TextButton, l.authCreateAccount));
  await tester.pumpAndSettle();
  expect(find.byType(CreateAccountScreen), findsOneWidget);
}

Future<void> _openReset(WidgetTester tester, AppLocalizations l) async {
  await _tap(tester, find.widgetWithText(TextButton, l.authForgotPassword));
  await tester.pumpAndSettle();
  expect(find.byType(ForgotPasswordScreen), findsOneWidget);
}

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('welcome actions and sign-in Back ${locale.languageCode}', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final l = await _show(tester, _Account(), locale, signIn: false);
      for (final label in [l.authSignIn, l.authCreateAccount]) {
        final button = find.bySemanticsLabel(label);
        expect(button, findsOneWidget);
        await tester.ensureVisible(button);
        await tester.pump();
        expect(
          tester.getSemantics(button),
          matchesSemantics(
            label: label,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            isFocusable: true,
            hasFocusAction: true,
          ),
        );
      }
      await _tap(tester, find.widgetWithText(FilledButton, l.authSignIn));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      await _tap(tester, find.widgetWithText(TextButton, l.actionBack));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await _tap(tester, find.widgetWithText(FilledButton, l.authSignIn));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('direct registration navigation ${locale.languageCode}', (
      tester,
    ) async {
      final l = await _show(tester, _Account(), locale, signIn: false);
      await _tap(
        tester,
        find.widgetWithText(OutlinedButton, l.authCreateAccount),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CreateAccountScreen), findsOneWidget);
      await _tap(tester, find.widgetWithText(TextButton, l.authSignIn));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      await _tap(tester, find.widgetWithText(TextButton, l.actionBack));
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(OutlinedButton, l.authCreateAccount),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(SignInScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'stale welcome callbacks cannot stack routes ${locale.languageCode}',
      (tester) async {
        final account = _Account();
        final l = await _show(tester, account, locale, signIn: false);
        final welcome = tester.widget<WelcomeScreen>(
          find.byType(WelcomeScreen),
        );
        welcome.onCreateAccount();
        welcome.onCreateAccount();
        welcome.onSignIn();
        await tester.pumpAndSettle();
        expect(find.byType(CreateAccountScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);
        welcome.onSignIn();
        welcome.onCreateAccount();
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(CreateAccountScreen), findsNothing);
        final oldSignIn = tester.widget<SignInScreen>(
          find.byType(SignInScreen),
        );
        await _tap(tester, find.widgetWithText(TextButton, l.actionBack));
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);
        welcome.onCreateAccount();
        welcome.onSignIn();
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);
        await _tap(tester, find.widgetWithText(FilledButton, l.authSignIn));
        await tester.pumpAndSettle();
        oldSignIn.onSubmit('person@example.test', 'Password123!');
        oldSignIn.onCreateAccount();
        oldSignIn.onBack?.call();
        await tester.pumpAndSettle();
        expect(account.signIns, 0);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(CreateAccountScreen), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'reset acceptance and pending controls ${locale.languageCode}',
      (tester) async {
        final account = _Account();
        final l = await _show(tester, account, locale);
        await _openReset(tester, l);
        await tester.enterText(find.byType(TextField), 'person@example.test');
        final stale = tester.widget<ForgotPasswordScreen>(
          find.byType(ForgotPasswordScreen),
        );
        await _tap(tester, find.byType(FilledButton));
        expect(account.resetEmails, ['person@example.test']);
        stale.onSubmit('duplicate@example.test');
        stale.onBack!();
        await tester.pump();
        expect(find.byType(ForgotPasswordScreen), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, l.actionBack))
              .onPressed,
          isNull,
        );
        expect(account.resetEmails, hasLength(1));
        account.reset.complete(const AccountSuccess<void>(null));
        await tester.pumpAndSettle();
        expect(find.byType(ResetEmailSentScreen), findsOneWidget);
        expect(find.byType(ForgotPasswordScreen), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(find.text(l.resetSentTitle), findsOneWidget);
        expect(find.text(l.resetSentBody), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, l.actionContinue),
          findsOneWidget,
        );
        stale.onSubmit('late@example.test');
        stale.onBack!();
        await tester.pumpAndSettle();
        expect(account.resetEmails, ['person@example.test']);
        expect(find.byType(ResetEmailSentScreen), findsOneWidget);
        final confirmation = tester.widget<ResetEmailSentScreen>(
          find.byType(ResetEmailSentScreen),
        );
        await _tap(tester, find.widgetWithText(FilledButton, l.actionContinue));
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        await _openRegistration(tester, l);
        stale.onSubmit('later@example.test');
        stale.onBack!();
        confirmation.onDone();
        await tester.pumpAndSettle();
        expect(account.resetEmails, ['person@example.test']);
        expect(find.byType(CreateAccountScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('confirmation system Back ${locale.languageCode}', (
      tester,
    ) async {
      final account = _Account();
      final l = await _show(tester, account, locale);
      await _openReset(tester, l);
      await tester.enterText(find.byType(TextField), 'person@example.test');
      await _tap(tester, find.byType(FilledButton));
      account.reset.complete(const AccountSuccess<void>(null));
      await tester.pumpAndSettle();
      expect(find.byType(ResetEmailSentScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(ResetEmailSentScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'registration validation and acceptance ${locale.languageCode}',
      (tester) async {
        final account = _Account();
        final l = await _show(tester, account, locale);
        await _openRegistration(tester, l);
        await tester.enterText(
          find.byType(TextField).at(0),
          'person@example.test',
        );
        await tester.enterText(find.byType(TextField).at(1), 'Password123!');
        await tester.enterText(find.byType(TextField).at(2), 'different');
        await _tap(tester, find.byType(FilledButton));
        expect(find.text(l.authPasswordMismatch), findsOneWidget);
        expect(find.text(l.authTermsRequired), findsOneWidget);
        expect(account.registrations, isEmpty);
        await tester.enterText(find.byType(TextField).at(2), 'Password123!');
        await _tap(tester, find.byType(CheckboxListTile));
        final stale = tester.widget<CreateAccountScreen>(
          find.byType(CreateAccountScreen),
        );
        await _tap(tester, find.byType(FilledButton));
        expect(account.registrations, hasLength(1));
        stale.onSubmit(
          'duplicate@example.test',
          'Password123!',
          'Password123!',
          true,
        );
        stale.onSignIn();
        await tester.pump();
        expect(find.byType(CreateAccountScreen), findsOneWidget);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isTrue,
        );
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, l.authSignIn))
              .onPressed,
          isNull,
        );
        expect(account.registrations, hasLength(1));
        account.registration.complete(
          const AccountSuccess(AccountRegistration('private-returned-user-id')),
        );
        await tester.pumpAndSettle();
        expect(find.text(l.authRegistrationAccepted), findsOneWidget);
        expect(find.textContaining('private-returned-user-id'), findsNothing);
        expect(find.byType(VerifyEmailScreen), findsNothing);
        await _tap(tester, find.widgetWithText(TextButton, l.authSignIn));
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    for (final code in [
      AccountFailureCode.network,
      AccountFailureCode.unavailable,
    ]) {
      testWidgets('reset typed $code ${locale.languageCode}', (tester) async {
        final account = _Account();
        final l = await _show(tester, account, locale);
        await _openReset(tester, l);
        await tester.enterText(find.byType(TextField), 'person@example.test');
        await _tap(tester, find.byType(FilledButton));
        account.reset.complete(AccountFailureResult(AccountFailure(code)));
        await tester.pumpAndSettle();
        expect(
          find.text(
            code == AccountFailureCode.network
                ? l.authConnectionFailed
                : l.authResetRequestFailed,
          ),
          findsOneWidget,
        );
        expect(find.text(l.resetSentBody), findsNothing);
      });

      testWidgets('registration typed $code ${locale.languageCode}', (
        tester,
      ) async {
        final account = _Account();
        final l = await _show(tester, account, locale);
        await _openRegistration(tester, l);
        await tester.enterText(
          find.byType(TextField).at(0),
          'person@example.test',
        );
        await tester.enterText(find.byType(TextField).at(1), 'Password123!');
        await tester.enterText(find.byType(TextField).at(2), 'Password123!');
        await _tap(tester, find.byType(CheckboxListTile));
        await _tap(tester, find.byType(FilledButton));
        expect(account.registrations, hasLength(1));
        account.registration.complete(
          AccountFailureResult(AccountFailure(code)),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            code == AccountFailureCode.network
                ? l.stateOffline
                : l.authRegistrationFailed,
          ),
          findsOneWidget,
        );
        expect(find.text(l.authRegistrationAccepted), findsNothing);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isTrue,
        );
      });
    }

    testWidgets(
      'sign-in unavailable and pending links ${locale.languageCode}',
      (tester) async {
        final account = _Account();
        final l = await _show(tester, account, locale);
        await tester.enterText(
          find.byType(TextField).first,
          'person@example.test',
        );
        await tester.enterText(find.byType(TextField).last, 'Password123!');
        final stale = tester.widget<SignInScreen>(find.byType(SignInScreen));
        await _tap(tester, find.byType(FilledButton));
        expect(account.signIns, 1);
        stale.onSubmit('duplicate@example.test', 'Password123!');
        stale.onForgotPassword();
        stale.onCreateAccount();
        stale.onBack?.call();
        await tester.pump();
        expect(account.signIns, 1);
        expect(find.byType(SignInScreen), findsOneWidget);
        for (final label in [
          l.authForgotPassword,
          l.authCreateAccount,
          l.actionBack,
        ]) {
          expect(
            tester
                .widget<TextButton>(find.widgetWithText(TextButton, label))
                .onPressed,
            isNull,
          );
        }
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(
          await Navigator.of(
            tester.element(find.byType(SignInScreen)),
          ).maybePop(),
          isFalse,
        );
        expect(find.byType(SignInScreen), findsOneWidget);
        account.signIn.complete(
          const AccountFailureResult(
            AccountFailure(AccountFailureCode.unavailable),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(l.authSignInUnavailable), findsOneWidget);
        expect(find.text(l.authWrongCredentials), findsNothing);
      },
    );

    testWidgets(
      'system Back ignores late reset completion ${locale.languageCode}',
      (tester) async {
        final account = _Account();
        final l = await _show(tester, account, locale);
        await _openReset(tester, l);
        await tester.enterText(find.byType(TextField), 'person@example.test');
        await _tap(tester, find.byType(FilledButton));
        expect(account.resetEmails, hasLength(1));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        account.reset.complete(const AccountSuccess<void>(null));
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.text(l.resetSentBody), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
