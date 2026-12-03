import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/core/config/server_config.dart';
import 'package:mirrorline/core/services/incoming_uri_source.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/ui/account_action_screen.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Links implements IncomingUriSource {
  _Links({this.initial});
  final Uri? initial;
  final updates = StreamController<Uri>.broadcast();

  @override
  Future<Uri?> initialUri() async => initial;

  @override
  Stream<Uri> get uriStream => updates.stream;
}

class _Account implements AccountController {
  @override
  Stream<int> get accountTransitions => const Stream.empty();
  final changes = StreamController<AccountUiState>.broadcast();
  var calls = 0;
  var resetCalls = 0;
  AccountResult<void> resetResult = const AccountFailureResult(
    AccountFailure(AccountFailureCode.validation),
  );
  final resetRequests = <String>[];
  @override
  AccountUiState state = const AccountUiState();

  @override
  int get accountGeneration => 0;

  @override
  Stream<AccountUiState> get stateChanges => changes.stream;

  @override
  Future<AccountResult<void>> verifyEmail(String token) async {
    calls++;
    return const AccountSuccess<void>(null);
  }

  @override
  Future<AccountResult<void>> resetPassword({
    required String token,
    required String password,
  }) async {
    resetCalls++;
    return resetResult;
  }

  @override
  Future<AccountResult<void>> requestPasswordReset(String email) async {
    resetRequests.add(email);
    return const AccountSuccess<void>(null);
  }

  void working(bool working) {
    state = AccountUiState(isWorking: working);
    changes.add(state);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uri _link(String path) => ServerConfig.baseUri.replace(
  path: '/v1/auth/$path',
  fragment: List.filled(43, 'a').join(),
);

Future<void> _show(
  WidgetTester tester,
  _Links links,
  _Account account, {
  Future<void>? initialization,
  Locale locale = const Locale('en'),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  addTearDown(links.updates.close);
  addTearDown(account.changes.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        incomingUriSourceProvider.overrideWithValue(links),
        accountControllerProvider.overrideWithValue(account),
        replayRetentionProvider.overrideWith((_) {}),
      ],
      child: MirrorLineApp(initialization: initialization),
    ),
  );
}

void main() {
  testWidgets('cold link waits for startup, de-duplicates and opens sign-in', (
    tester,
  ) async {
    final startup = Completer<void>();
    final link = _link('verify-email');
    final links = _Links(initial: link);
    final account = _Account();
    await _show(tester, links, account, initialization: startup.future);
    links.updates.add(link);
    await tester.pump();
    expect(find.byType(AccountActionScreen), findsNothing);
    startup.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AccountActionScreen), findsOneWidget);
    expect(account.calls, 0);
    final l = AppLocalizations.of(
      tester.element(find.byType(AccountActionScreen)),
    );
    await tester.tap(find.text(l.accountActionConfirmVerify));
    await tester.pumpAndSettle();
    expect(account.calls, 1);
    expect(find.text(l.accountActionVerified), findsOneWidget);
    await tester.tap(find.text(l.accountActionOk));
    await tester.pumpAndSettle();
    expect(find.byType(AccountActionScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('warm link waits for an ongoing account operation', (
    tester,
  ) async {
    final links = _Links();
    final account = _Account();
    await _show(tester, links, account);
    await tester.pumpAndSettle();
    links.updates.add(_link('verify-email').replace(host: 'other.example'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountActionScreen), findsNothing);
    account.working(true);
    links.updates.add(_link('reset-password'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountActionScreen), findsNothing);
    account.working(false);
    await tester.pumpAndSettle();
    expect(find.byType(AccountActionScreen), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(AccountActionScreen), findsNothing);
  });

  testWidgets('warm link returns to sign-in on a replacement entry shell', (
    tester,
  ) async {
    final links = _Links();
    final account = _Account();
    await _show(tester, links, account);
    await tester.pumpAndSettle();
    unawaited(
      Navigator.of(tester.element(find.byType(WelcomeScreen))).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const PrimaryAppShell()),
      ),
    );
    await tester.pumpAndSettle();
    links.updates.add(_link('verify-email'));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(
      tester.element(find.byType(AccountActionScreen)),
    );
    await tester.tap(find.text(l.accountActionConfirmVerify));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.accountActionOk));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(account.calls, 1);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    for (final manual in [false, true]) {
      testWidgets(
        'reset success returns to sign-in ${locale.languageCode} manual=$manual',
        (tester) async {
          final links = _Links(
            initial: manual ? null : _link('reset-password'),
          );
          final account = _Account()
            ..resetResult = const AccountSuccess<void>(null);
          await _show(tester, links, account, locale: locale);
          await tester.pumpAndSettle();
          if (manual) {
            final l = AppLocalizations.of(
              tester.element(find.byType(WelcomeScreen)),
            );
            await tester.tap(find.widgetWithText(FilledButton, l.authSignIn));
            await tester.pumpAndSettle();
            await tester.tap(
              find.widgetWithText(TextButton, l.authForgotPassword),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text(l.accountActionCode));
            await tester.pumpAndSettle();
          }
          final l = AppLocalizations.of(
            tester.element(find.byType(AccountActionScreen)),
          );
          final fields = find.byType(TextField);
          final offset = manual ? 1 : 0;
          if (manual) await tester.enterText(fields.first, 'manual-code');
          await tester.enterText(fields.at(offset), 'StrongPassword1');
          await tester.enterText(fields.at(offset + 1), 'StrongPassword1');
          await tester.ensureVisible(find.text(l.accountActionConfirmReset));
          await tester.tap(find.text(l.accountActionConfirmReset));
          await tester.pumpAndSettle();
          expect(account.resetCalls, 1);
          expect(find.text(l.resetSuccess), findsOneWidget);
          expect(find.byType(TextField), findsNothing);
          await tester.tap(find.text(l.accountActionOk));
          await tester.pumpAndSettle();
          expect(find.byType(SignInScreen), findsOneWidget);
          expect(find.byType(AccountActionScreen), findsNothing);
        },
      );
    }
    for (final accepted in [false, true]) {
      testWidgets(
        'manual reset recovery ${locale.languageCode} ${accepted ? 'accepted' : 'direct'}',
        (tester) async {
          final links = _Links();
          final account = _Account();
          await _show(tester, links, account, locale: locale);
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(WelcomeScreen)),
          );
          await tester.tap(find.widgetWithText(FilledButton, l.authSignIn));
          await tester.pumpAndSettle();
          await tester.tap(
            find.widgetWithText(TextButton, l.authForgotPassword),
          );
          await tester.pumpAndSettle();
          expect(find.byType(ForgotPasswordScreen), findsOneWidget);
          if (accepted) {
            await tester.enterText(
              find.byType(TextField),
              'person@example.test',
            );
            await tester.tap(find.text(l.resetSend));
            await tester.pumpAndSettle();
            expect(find.byType(ResetEmailSentScreen), findsOneWidget);
          }
          await tester.tap(find.text(l.accountActionCode));
          await tester.pumpAndSettle();
          expect(find.byType(AccountActionScreen), findsOneWidget);
          final fields = find.byType(TextField);
          await tester.enterText(fields.at(0), 'manual-code');
          await tester.enterText(fields.at(1), 'StrongPassword1');
          await tester.enterText(fields.at(2), 'StrongPassword1');
          await tester.ensureVisible(find.text(l.accountActionConfirmReset));
          await tester.tap(find.text(l.accountActionConfirmReset));
          await tester.pumpAndSettle();
          expect(account.resetCalls, 1);
          expect(
            find.text(l.accountActionResetValidationFailed),
            findsOneWidget,
          );
          final requestsBeforeRecovery = account.resetRequests.length;
          await tester.ensureVisible(find.text(l.accountActionRequestNewLink));
          await tester.tap(find.text(l.accountActionRequestNewLink));
          await tester.pumpAndSettle();
          expect(find.byType(AccountActionScreen), findsNothing);
          expect(find.byType(ResetEmailSentScreen), findsNothing);
          expect(find.byType(ForgotPasswordScreen), findsOneWidget);
          expect(account.resetRequests, hasLength(requestsBeforeRecovery));
          await tester.enterText(find.byType(TextField), 'new@example.test');
          await tester.tap(find.text(l.resetSend));
          await tester.pumpAndSettle();
          expect(account.resetRequests.last, 'new@example.test');
          expect(find.byType(ResetEmailSentScreen), findsOneWidget);
          await tester.tap(find.text(l.actionContinue));
          await tester.pumpAndSettle();
          expect(find.byType(SignInScreen), findsOneWidget);
        },
      );
    }

    for (final warm in [false, true]) {
      testWidgets(
        'reset-link recovery ${locale.languageCode} ${warm ? 'warm' : 'cold'}',
        (tester) async {
          final link = _link('reset-password');
          final links = _Links(initial: warm ? null : link);
          final account = _Account();
          await _show(tester, links, account, locale: locale);
          await tester.pumpAndSettle();
          if (warm) {
            links.updates.add(link);
            await tester.pumpAndSettle();
          }
          expect(find.byType(AccountActionScreen), findsOneWidget);
          final l = AppLocalizations.of(
            tester.element(find.byType(AccountActionScreen)),
          );
          expect(account.resetCalls, 0);
          final fields = find.byType(TextField);
          await tester.enterText(fields.at(0), 'StrongPassword1');
          await tester.enterText(fields.at(1), 'StrongPassword1');
          await tester.tap(find.text(l.accountActionConfirmReset));
          await tester.pumpAndSettle();
          expect(account.resetCalls, 1);
          expect(
            find.text(l.accountActionResetValidationFailed),
            findsOneWidget,
          );
          await tester.tap(find.text(l.accountActionRequestNewLink));
          await tester.pumpAndSettle();
          expect(find.byType(AccountActionScreen), findsNothing);
          expect(find.byType(ForgotPasswordScreen), findsOneWidget);
          expect(account.resetRequests, isEmpty);
          links.updates.add(link);
          await tester.pumpAndSettle();
          expect(find.byType(AccountActionScreen), findsNothing);
          expect(find.byType(ForgotPasswordScreen), findsOneWidget);
          if (warm) {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.byType(WelcomeScreen), findsOneWidget);
            expect(find.byType(AccountActionScreen), findsNothing);
          } else {
            await tester.enterText(
              find.byType(TextField),
              'person@example.test',
            );
            await tester.tap(find.text(l.resetSend));
            await tester.pumpAndSettle();
            expect(account.resetRequests, ['person@example.test']);
            expect(find.byType(ResetEmailSentScreen), findsOneWidget);
            await tester.tap(find.text(l.actionContinue));
            await tester.pumpAndSettle();
            expect(find.byType(WelcomeScreen), findsOneWidget);
            expect(find.byType(AccountActionScreen), findsNothing);
          }
        },
      );
    }
  }
}
