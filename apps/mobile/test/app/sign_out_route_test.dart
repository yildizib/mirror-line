import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui_service/authenticated_session_controller.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Session implements AuthenticatedSessionController {
  int calls = 0;
  Completer<SignOutOutcome> pending = Completer();

  @override
  Future<SignOutOutcome> confirmLogout() {
    calls++;
    return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> show(
    WidgetTester tester,
    _Session session,
    SettingsRole role, {
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticatedSessionControllerProvider.overrideWithValue(session),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('tr')],
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openSignOut(context, role),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final role in SettingsRole.values) {
    testWidgets('$role cancel and back do not sign out', (tester) async {
      final session = _Session();
      await show(tester, session, role);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(session.calls, 0);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(session.calls, 0);
    });

    testWidgets('$role busy fences duplicate and back; local failure retries', (
      tester,
    ) async {
      final session = _Session();
      await show(tester, session, role);
      await tester.tap(find.text('Sign out'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(session.calls, 1);
      expect(find.text('Do you want to sign out?'), findsOneWidget);
      session.pending.complete(SignOutOutcome.localClearFailed);
      await tester.pumpAndSettle();
      expect(
        find.text('Couldn’t clear the session on this phone. Try again.'),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Do you want to sign out?'), findsOneWidget);
      session.pending = Completer();
      await tester.tap(find.text('Sign out'));
      await tester.pump();
      expect(session.calls, 2);
      session.pending.complete(SignOutOutcome.superseded);
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    for (final outcome in [
      SignOutOutcome.signedOut,
      SignOutOutcome.remoteUnconfirmed,
    ]) {
      testWidgets('$role $outcome removes private navigation', (tester) async {
        final session = _Session();
        await show(tester, session, role);
        await tester.tap(find.text('Sign out'));
        await tester.pump();
        session.pending.complete(outcome);
        await tester.pumpAndSettle();
        expect(find.text('open'), findsNothing);
        expect(find.text('Do you want to sign out?'), findsNothing);
        if (outcome == SignOutOutcome.remoteUnconfirmed) {
          expect(
            find.text(
              'Signed out on this phone; server sign-out could not be confirmed.',
            ),
            findsOneWidget,
          );
        }
      });
    }
  }

  testWidgets('Turkish confirmation fits a small screen at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _Session();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('tr')],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: SignOutConfirmationScreen(
          role: SettingsRole.source,
          onConfirm: () {},
          onCancel: () {},
        ),
      ),
    );
    expect(find.text('Çıkış yapmak istiyor musun?'), findsOneWidget);
    expect(session.calls, 0);
    expect(tester.takeException(), isNull);
  });
}
