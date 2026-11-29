import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui/startup_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/settings/facade/appearance_preference_facade.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Account implements AccountController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Appearance extends AppearancePreferenceFacade {
  @override
  Future<ThemeMode> read() async => ThemeMode.system;
}

Future<void> _show(
  WidgetTester tester, {
  Future<void>? initialization,
  Locale locale = const Locale('en'),
  VoidCallback? onRetentionStarted,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountControllerProvider.overrideWithValue(_Account()),
        appearancePreferenceFacadeProvider.overrideWithValue(_Appearance()),
        replayRetentionProvider.overrideWith((ref) {
          onRetentionStarted?.call();
        }),
      ],
      child: MirrorLineApp(initialization: initialization),
    ),
  );
}

void main() {
  testWidgets('no initialization keeps the existing Welcome startup', (
    tester,
  ) async {
    await _show(tester);
    await tester.pump();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(AccountLaunchScreen), findsNothing);
  });

  testWidgets('completed initialization does not impose a delay', (
    tester,
  ) async {
    await _show(tester, initialization: Future<void>.value());
    await tester.pump();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(AccountLaunchScreen), findsNothing);
  });

  for (final data in [
    (
      locale: const Locale('en'),
      preparing: 'Preparing MirrorLine…',
      slow: 'Startup is taking longer than expected.',
    ),
    (
      locale: const Locale('tr'),
      preparing: 'MirrorLine hazırlanıyor…',
      slow: 'Başlangıç beklenenden uzun sürüyor.',
    ),
  ]) {
    testWidgets('pending startup and slow threshold ${data.locale}', (
      tester,
    ) async {
      final initialization = Completer<void>();
      await _show(
        tester,
        initialization: initialization.future,
        locale: data.locale,
      );
      expect(find.byType(AccountLaunchScreen), findsOneWidget);
      expect(find.text(data.preparing), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.text(data.slow), findsNothing);

      await tester.pump(const Duration(milliseconds: 2999));
      expect(find.text(data.slow), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text(data.slow), findsOneWidget);

      initialization.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(AccountLaunchScreen), findsNothing);
      expect(find.text(data.slow), findsNothing);
    });
  }

  testWidgets('completion before slow threshold shows Welcome immediately', (
    tester,
  ) async {
    final initialization = Completer<void>();
    var retentionStarts = 0;
    await _show(
      tester,
      initialization: initialization.future,
      onRetentionStarted: () => retentionStarts++,
    );
    expect(retentionStarts, 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(retentionStarts, 0);
    initialization.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(AccountLaunchScreen), findsNothing);
    expect(retentionStarts, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Startup is taking longer than expected.'), findsNothing);
  });

  testWidgets('disposing a pending startup cancels its timer', (tester) async {
    final initialization = Completer<void>();
    await _show(tester, initialization: initialization.future);
    await tester.pumpWidget(const SizedBox.shrink());
    initialization.complete();
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    // The widget test framework checks for outstanding timers at test teardown.
  });

  testWidgets('pending startup fits a narrow screen at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final initialization = Completer<void>();
    await _show(tester, initialization: initialization.future);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Preparing MirrorLine…'), findsOneWidget);
    expect(
      find.text('Startup is taking longer than expected.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    initialization.complete();
    await tester.pump();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
