import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/permissions/ui/main_notification_onboarding_route.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Gateway implements PermissionStatusGateway {
  _Gateway(this.current);
  PermissionState current;
  int requests = 0;
  int settingsOpens = 0;
  final reads = <PermissionKind>[];
  bool settingsResult = false;
  Completer<void>? requestWait;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    reads.add(kind);
    return current;
  }

  @override
  Future<void> requestSourceNotifications() async {}

  @override
  Future<void> requestContacts() async {}

  @override
  Future<void> requestCalls() async {}

  @override
  Future<void> requestSms() async {}

  @override
  Future<void> requestNotifications() async {
    requests++;
    await requestWait?.future;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpens++;
    return settingsResult;
  }

  @override
  Future<bool> openNotificationAccessSettings() async => false;
}

Future<void> _show(
  WidgetTester tester,
  _Gateway gateway, {
  VoidCallback? onContinue,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        permissionStatusFacadeProvider.overrideWithValue(
          PermissionStatusFacade(gateway),
        ),
      ],
      child: MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MainNotificationOnboardingRoute(onContinue: onContinue ?? () {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

PermissionPresentation _presentation(WidgetTester tester) => tester
    .widget<MainNotificationPermissionScreen>(
      find.byType(MainNotificationPermissionScreen),
    )
    .state;

void main() {
  for (final entry in {
    PermissionState.granted: PermissionPresentation.granted,
    PermissionState.permanentlyDenied: PermissionPresentation.permanentlyDenied,
    PermissionState.denied: PermissionPresentation.notRequested,
    PermissionState.unknown: PermissionPresentation.unavailable,
    PermissionState.unavailable: PermissionPresentation.unavailable,
  }.entries) {
    testWidgets('initial ${entry.key} is shown truthfully', (tester) async {
      final gateway = _Gateway(entry.key);
      var continued = false;
      await _show(tester, gateway, onContinue: () => continued = true);
      expect(_presentation(tester), entry.value);
      expect(gateway.requests, 0);
      expect(gateway.reads, everyElement(PermissionKind.notifications));
      await tester.tap(
        find.text(entry.key == PermissionState.denied ? 'Not now' : 'Continue'),
      );
      expect(continued, isTrue);
    });
  }

  testWidgets(
    'explicit request rereads status and disables actions while busy',
    (tester) async {
      final gateway = _Gateway(PermissionState.denied)
        ..requestWait = Completer<void>();
      var continued = false;
      await _show(tester, gateway, onContinue: () => continued = true);
      await tester.tap(find.text('Allow'));
      await tester.pump();
      expect(_presentation(tester), PermissionPresentation.checking);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Continue'))
            .onPressed,
        isNull,
      );
      expect(continued, isFalse);
      gateway.current = PermissionState.granted;
      gateway.requestWait!.complete();
      await tester.pumpAndSettle();
      expect(_presentation(tester), PermissionPresentation.granted);
      expect(gateway.requests, 1);
      expect(gateway.reads, everyElement(PermissionKind.notifications));
    },
  );

  testWidgets('settings failure is shown and resume rereads the OS', (
    tester,
  ) async {
    final gateway = _Gateway(PermissionState.permanentlyDenied);
    await _show(tester, gateway);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(gateway.settingsOpens, 1);
    expect(find.text('Could not open Settings.'), findsOneWidget);
    gateway.current = PermissionState.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(_presentation(tester), PermissionPresentation.granted);
    expect(gateway.requests, 0);
  });
}
