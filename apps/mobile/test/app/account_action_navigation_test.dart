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
  final changes = StreamController<AccountUiState>.broadcast();
  var calls = 0;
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
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.platformDispatcher.localesTestValue = [const Locale('en')];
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
}
