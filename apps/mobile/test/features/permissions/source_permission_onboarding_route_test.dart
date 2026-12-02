import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/permissions/ui/source_permission_onboarding_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';

class _Gateway implements PermissionStatusGateway {
  final states = <PermissionKind, PermissionState>{
    for (final kind in PermissionKind.values) kind: PermissionState.denied,
  };
  int calls = 0;
  int sms = 0;
  int sourceNotifications = 0;
  int contacts = 0;
  int listenerSettings = 0;
  int appSettings = 0;
  bool opened = false;
  bool callsFail = false;
  Completer<void>? callWait;

  @override
  Future<PermissionState> status(PermissionKind kind) async => states[kind]!;
  @override
  Future<void> requestCalls() async {
    calls++;
    if (callsFail) throw StateError('request failed');
    await callWait?.future;
  }

  @override
  Future<void> requestSms() async => sms++;
  @override
  Future<void> requestNotifications() async {}
  @override
  Future<void> requestSourceNotifications() async {
    sourceNotifications++;
  }

  @override
  Future<void> requestContacts() async {
    contacts++;
  }

  @override
  Future<bool> openSettings() async {
    appSettings++;
    return opened;
  }

  @override
  Future<bool> openNotificationAccessSettings() async {
    listenerSettings++;
    return opened;
  }
}

void main() {
  for (final locale in ['en', 'tr']) {
    testWidgets(
      'Source setup requests only explicit steps and continues ($locale)',
      (tester) async {
        final gateway = _Gateway();
        var completed = false;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              permissionStatusFacadeProvider.overrideWithValue(
                PermissionStatusFacade(gateway),
              ),
              reliabilityStatusProvider.overrideWith(
                (ref) async => const ReliabilityStatus(
                  battery: PermissionState.granted,
                  autoStartAvailable: false,
                  androidSupported: true,
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: SourcePermissionOnboardingRoute(
                onCompleted: () => completed = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            locale == 'tr'
                ? 'Kaynak özelliklerini ayarla'
                : 'Set up Source features',
          ),
          findsOneWidget,
        );
        expect(gateway.calls, 0);
        final next = locale == 'tr' ? 'Devam et' : 'Continue';
        final allow = locale == 'tr' ? 'İzin ver' : 'Allow';
        await tester.ensureVisible(find.text(next));
        await tester.tap(find.text(next));
        await tester.pump();
        gateway.callWait = Completer();
        await tester.tap(find.text(allow));
        await tester.pump();
        expect(gateway.calls, 1);
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, next))
              .onPressed,
          isNull,
        );
        gateway.states[PermissionKind.calls] = PermissionState.granted;
        gateway.callWait!.complete();
        await tester.pumpAndSettle();
        expect(
          find.text(locale == 'tr' ? 'İzin verildi' : 'Permission granted'),
          findsOneWidget,
        );
        await tester.tap(find.text(next));
        await tester.pump();
        await tester.tap(find.text(allow));
        await tester.pumpAndSettle();
        expect(gateway.sms, 1);
        await tester.tap(find.text(next));
        await tester.pump();
        await tester.tap(
          find.text(locale == 'tr' ? 'Ayarları aç' : 'Open Settings'),
        );
        await tester.pumpAndSettle();
        expect(gateway.listenerSettings, 1);
        expect(gateway.appSettings, 0);
        expect(
          find.text(
            locale == 'tr'
                ? 'İşlem tamamlanamadı. Tekrar dene.'
                : 'The action could not be completed. Try again.',
          ),
          findsOneWidget,
        );
        gateway.states[PermissionKind.appAccess] = PermissionState.granted;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(locale == 'tr' ? 'İzin verildi' : 'Permission granted'),
          findsOneWidget,
        );
        await tester.tap(find.text(next));
        await tester.pump();
        await tester.tap(find.text(allow));
        await tester.pumpAndSettle();
        expect(gateway.sourceNotifications, 1);
        await tester.tap(find.text(next));
        await tester.pump();
        await tester.tap(find.text(locale == 'tr' ? 'Atla' : 'Skip'));
        await tester.pump();
        expect(gateway.contacts, 0);
        await tester.tap(find.text(next));
        await tester.pump();
        expect(
          find.text(
            locale == 'tr'
                ? 'Otomatik başlatma durumu doğrulanamaz'
                : 'Auto-start status cannot be verified',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(next));
        await tester.pump();
        expect(
          find.text(locale == 'tr' ? 'Özellik özeti' : 'Feature summary'),
          findsOneWidget,
        );
        expect(
          find.text(locale == 'tr' ? 'Etkinleştirilmedi' : 'Not enabled'),
          findsOneWidget,
        );
        gateway.states[PermissionKind.contacts] = PermissionState.granted;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(locale == 'tr' ? 'Etkinleştirilmedi' : 'Not enabled'),
          findsNothing,
        );
        final contactsRow = find.ancestor(
          of: find.text(locale == 'tr' ? 'Kişi adları' : 'Contact names'),
          matching: find.byType(ApprovedRow),
        );
        expect(
          find.descendant(
            of: contactsRow,
            matching: find.text(
              locale == 'tr' ? 'İzin verildi' : 'Permission granted',
            ),
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.text(locale == 'tr' ? 'Tamam' : 'Done'),
        );
        await tester.tap(find.text(locale == 'tr' ? 'Tamam' : 'Done'));
        expect(completed, isTrue);
      },
    );
  }
  testWidgets('unknown status can be rechecked and failed request is visible', (
    tester,
  ) async {
    final gateway = _Gateway()
      ..states[PermissionKind.calls] = PermissionState.unknown;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          permissionStatusFacadeProvider.overrideWithValue(
            PermissionStatusFacade(gateway),
          ),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SourcePermissionOnboardingRoute(onCompleted: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Status unknown'), findsOneWidget);
    gateway.states[PermissionKind.calls] = PermissionState.denied;
    await tester.tap(find.text('Check status again'));
    await tester.pumpAndSettle();
    expect(gateway.calls, 0);
    gateway.callsFail = true;
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(gateway.calls, 1);
    expect(
      find.text('The action could not be completed. Try again.'),
      findsOneWidget,
    );
  });
}
