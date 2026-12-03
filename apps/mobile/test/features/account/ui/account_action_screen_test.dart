import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/domain/account_action_link.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/ui/account_action_screen.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Account implements AccountController {
  final result = Completer<AccountResult<void>>();
  int calls = 0;
  String? token;
  String? password;
  @override
  int accountGeneration = 0;
  final transitions = StreamController<int>.broadcast(sync: true);
  @override
  Stream<int> get accountTransitions => transitions.stream;

  @override
  Future<AccountResult<void>> verifyEmail(String token) {
    calls++;
    this.token = token;
    return result.future;
  }

  @override
  Future<AccountResult<void>> resetPassword({
    required String token,
    required String password,
  }) {
    calls++;
    this.token = token;
    this.password = password;
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AppLocalizations> _show(
  WidgetTester tester,
  _Account account,
  AccountActionKind kind, {
  String? token,
  Locale locale = const Locale('en'),
  VoidCallback? onComplete,
  VoidCallback? onRequestNewResetLink,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [accountControllerProvider.overrideWithValue(account)],
      child: MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: const [Locale('en'), Locale('tr')],
        home: AccountActionScreen(
          kind: kind,
          initialToken: token,
          onComplete: onComplete ?? () {},
          onRequestNewResetLink: onRequestNewResetLink,
        ),
      ),
    ),
  );
  return AppLocalizations.of(tester.element(find.byType(AccountActionScreen)));
}

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
}

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    for (final token in <String?>[null, 'link-token']) {
      testWidgets(
        'reset validation offers recovery and preserves fields $locale $token',
        (tester) async {
          final account = _Account();
          var requests = 0;
          final l = await _show(
            tester,
            account,
            AccountActionKind.resetPassword,
            token: token,
            locale: locale,
            onRequestNewResetLink: () => requests++,
          );
          final fields = find.byType(TextField);
          final offset = token == null ? 1 : 0;
          if (token == null) {
            await tester.enterText(fields.at(0), 'manual-token');
          }
          await tester.enterText(fields.at(offset), 'StrongPassword1');
          await tester.enterText(fields.at(offset + 1), 'StrongPassword1');
          expect(account.calls, 0);
          await _tap(tester, l.accountActionConfirmReset);
          account.result.complete(
            const AccountFailureResult(
              AccountFailure(AccountFailureCode.validation),
            ),
          );
          await tester.pump();
          expect(
            find.text(l.accountActionResetValidationFailed),
            findsOneWidget,
          );
          expect(
            find.ancestor(
              of: find.text(l.accountActionResetValidationFailed),
              matching: find.byType(InlineMessage),
            ),
            findsOneWidget,
          );
          expect(
            tester.widget<TextField>(fields.at(offset)).controller!.text,
            'StrongPassword1',
          );
          if (token == null) {
            expect(
              tester.widget<TextField>(fields.at(0)).controller!.text,
              'manual-token',
            );
          }
          final action = find.widgetWithText(
            TextButton,
            l.accountActionRequestNewLink,
          );
          await tester.ensureVisible(action);
          await tester.tap(action);
          await tester.pump();
          expect(requests, 1);
          expect(tester.widget<TextButton>(action).onPressed, isNull);
        },
      );
    }

    for (final change in ['account', 'controller', 'route', 'none']) {
      testWidgets('reset delayed exception respects $change boundary $locale', (
        tester,
      ) async {
        final first = _Account();
        final second = _Account();
        final current = StateProvider<_Account>((ref) => first);
        final container = ProviderContainer(
          overrides: [
            accountControllerProvider.overrideWith((ref) => ref.watch(current)),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: const [Locale('en'), Locale('tr')],
              home: const AccountActionScreen(
                kind: AccountActionKind.resetPassword,
                initialToken: 'link-token',
                onComplete: _noop,
              ),
            ),
          ),
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(AccountActionScreen)),
        );
        await tester.enterText(find.byType(TextField).at(0), 'StrongPassword1');
        await tester.enterText(find.byType(TextField).at(1), 'StrongPassword1');
        await _tap(tester, l.accountActionConfirmReset);
        if (change == 'account') {
          first.accountGeneration++;
          first.transitions.add(first.accountGeneration);
          await tester.pump();
          expect(
            tester
                .widget<TextField>(find.byType(TextField).first)
                .controller!
                .text,
            isEmpty,
          );
        }
        if (change == 'controller') {
          container.read(current.notifier).state = second;
          await tester.pump();
        }
        if (change == 'route') {
          unawaited(
            Navigator.of(tester.element(find.byType(AccountActionScreen))).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Other route')),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }
        first.result.completeError(StateError('late failure'));
        await tester.pump();
        if (change == 'route') {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(
          find.text(l.accountActionUnavailable),
          change == 'none' ? findsOneWidget : findsNothing,
        );
        expect(find.text(l.accountActionCongratulations), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, l.accountActionConfirmReset),
              )
              .onPressed,
          isNotNull,
        );
      });
    }

    for (final change in ['controller', 'route']) {
      testWidgets('reset delayed success respects $change boundary $locale', (
        tester,
      ) async {
        final first = _Account();
        final second = _Account();
        final current = StateProvider<_Account>((ref) => first);
        final container = ProviderContainer(
          overrides: [
            accountControllerProvider.overrideWith((ref) => ref.watch(current)),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: const [Locale('en'), Locale('tr')],
              home: const AccountActionScreen(
                kind: AccountActionKind.resetPassword,
                initialToken: 'link-token',
                onComplete: _noop,
              ),
            ),
          ),
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(AccountActionScreen)),
        );
        await tester.enterText(find.byType(TextField).at(0), 'StrongPassword1');
        await tester.enterText(find.byType(TextField).at(1), 'StrongPassword1');
        await _tap(tester, l.accountActionConfirmReset);
        if (change == 'controller') {
          container.read(current.notifier).state = second;
          await tester.pump();
        }
        if (change == 'route') {
          unawaited(
            Navigator.of(tester.element(find.byType(AccountActionScreen))).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Other route')),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }
        first.result.complete(const AccountSuccess<void>(null));
        await tester.pump();
        if (change == 'route') {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(find.text(l.accountActionUnavailable), findsNothing);
        expect(find.text(l.accountActionCongratulations), findsNothing);
        expect(find.text(l.resetSuccess), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, l.accountActionConfirmReset),
              )
              .onPressed,
          isNotNull,
        );
      });
    }

    for (final success in [true, false]) {
      testWidgets(
        'reset push pop before late ${success ? 'success' : 'error'} $locale',
        (tester) async {
          final account = _Account();
          final l = await _show(
            tester,
            account,
            AccountActionKind.resetPassword,
            token: 'link-token',
            locale: locale,
          );
          await tester.enterText(
            find.byType(TextField).at(0),
            'StrongPassword1',
          );
          await tester.enterText(
            find.byType(TextField).at(1),
            'StrongPassword1',
          );
          await _tap(tester, l.accountActionConfirmReset);
          unawaited(
            Navigator.of(tester.element(find.byType(AccountActionScreen))).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Other route')),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          if (success) {
            account.result.complete(const AccountSuccess<void>(null));
          } else {
            account.result.completeError(StateError('late failure'));
          }
          await tester.pumpAndSettle();
          expect(find.text(l.resetSuccess), findsNothing);
          expect(find.text(l.accountActionUnavailable), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(
                    FilledButton,
                    l.accountActionConfirmReset,
                  ),
                )
                .onPressed,
            isNotNull,
          );
        },
      );
    }

    testWidgets('verify requires confirmation and real success $locale', (
      tester,
    ) async {
      final account = _Account();
      var completed = false;
      final l = await _show(
        tester,
        account,
        AccountActionKind.verifyEmail,
        token: 'verify-token',
        locale: locale,
        onComplete: () => completed = true,
      );
      expect(account.calls, 0);
      expect(find.byType(TextField), findsNothing);
      await _tap(tester, l.accountActionConfirmVerify);
      expect(account.calls, 1);
      expect(account.token, 'verify-token');
      expect(find.text(l.accountActionCongratulations), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      account.result.complete(const AccountSuccess<void>(null));
      await tester.pump();
      expect(find.text(l.accountActionVerified), findsOneWidget);
      expect(completed, isFalse);
      await _tap(tester, l.accountActionOk);
      expect(completed, isTrue);
    });

    testWidgets('manual reset validates and submits once $locale', (
      tester,
    ) async {
      final account = _Account();
      final l = await _show(
        tester,
        account,
        AccountActionKind.resetPassword,
        locale: locale,
      );
      await _tap(tester, l.accountActionConfirmReset);
      expect(account.calls, 0);
      expect(find.text(l.authRequired), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), ' reset-code ');
      await tester.enterText(fields.at(1), 'StrongPassword1');
      await tester.enterText(fields.at(2), 'different');
      await _tap(tester, l.accountActionConfirmReset);
      expect(find.text(l.authPasswordMismatch), findsOneWidget);
      expect(account.calls, 0);
      await tester.enterText(fields.at(2), 'StrongPassword1');
      await _tap(tester, l.accountActionConfirmReset);
      expect(account.calls, 1);
      expect(account.token, 'reset-code');
      expect(account.password, 'StrongPassword1');
      account.result.complete(
        const AccountFailureResult(AccountFailure(AccountFailureCode.network)),
      );
      await tester.pump();
      expect(find.text(l.authConnectionFailed), findsOneWidget);
      expect(find.text(l.accountActionRequestNewLink), findsNothing);
      expect(
        tester.widget<TextField>(fields.at(1)).controller!.text,
        'StrongPassword1',
      );
      expect(find.text(l.accountActionCongratulations), findsNothing);
    });
  }

  testWidgets(
    'account transition replaces discarded link with manual code input',
    (tester) async {
      final account = _Account();
      final l = await _show(
        tester,
        account,
        AccountActionKind.resetPassword,
        token: 'old-link',
      );
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.enterText(find.byType(TextField).at(0), 'StrongPassword1');
      await tester.enterText(find.byType(TextField).at(1), 'StrongPassword1');
      await _tap(tester, l.accountActionConfirmReset);
      account.accountGeneration++;
      account.transitions.add(account.accountGeneration);
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(3));
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.controller!.text, isEmpty);
      }
      account.result.complete(const AccountSuccess<void>(null));
      await tester.pump();
      expect(find.text(l.resetSuccess), findsNothing);
      await tester.enterText(find.byType(TextField).at(0), 'new-code');
      await tester.enterText(find.byType(TextField).at(1), 'StrongPassword1');
      await tester.enterText(find.byType(TextField).at(2), 'StrongPassword1');
      await _tap(tester, l.accountActionConfirmReset);
      expect(account.token, 'new-code');
    },
  );

  testWidgets('account transition clears manual reset secrets immediately', (
    tester,
  ) async {
    final account = _Account();
    final l = await _show(tester, account, AccountActionKind.resetPassword);
    await tester.enterText(find.byType(TextField).at(0), 'private-token');
    await tester.enterText(find.byType(TextField).at(1), 'StrongPassword1');
    await tester.enterText(find.byType(TextField).at(2), 'StrongPassword1');
    await _tap(tester, l.accountActionConfirmReset);
    account.accountGeneration++;
    account.transitions.add(account.accountGeneration);
    await tester.pump();
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.controller!.text, isEmpty);
    }
    account.result.complete(const AccountSuccess<void>(null));
    await tester.pump();
    expect(find.text(l.resetSuccess), findsNothing);
  });

  testWidgets('discard response after account transition', (tester) async {
    final account = _Account();
    final l = await _show(
      tester,
      account,
      AccountActionKind.verifyEmail,
      token: 'token',
    );
    await _tap(tester, l.accountActionConfirmVerify);
    account.accountGeneration++;
    account.result.complete(const AccountSuccess<void>(null));
    await tester.pump();
    expect(find.text(l.accountActionCongratulations), findsNothing);
  });

  testWidgets('reset success requires backend confirmation', (tester) async {
    final account = _Account();
    final l = await _show(
      tester,
      account,
      AccountActionKind.resetPassword,
      token: 'token',
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'StrongPassword1');
    await tester.enterText(fields.at(1), 'StrongPassword1');
    await _tap(tester, l.accountActionConfirmReset);
    expect(find.text(l.resetSuccess), findsNothing);
    account.result.complete(const AccountSuccess<void>(null));
    await tester.pump();
    expect(find.text(l.resetSuccess), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('late response after disposal is ignored', (tester) async {
    final account = _Account();
    final l = await _show(
      tester,
      account,
      AccountActionKind.verifyEmail,
      token: 'token',
    );
    await _tap(tester, l.accountActionConfirmVerify);
    await tester.pumpWidget(const SizedBox());
    account.result.complete(const AccountSuccess<void>(null));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
