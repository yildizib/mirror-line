import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';

class FakeGateway implements PermissionStatusGateway {
  int requests = 0;
  int reads = 0;
  int settingsOpens = 0;
  int accessSettingsOpens = 0;
  PermissionState result = PermissionState.denied;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    reads++;
    return result;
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
    result = PermissionState.granted;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpens++;
    return false;
  }

  @override
  Future<bool> openNotificationAccessSettings() async {
    accessSettingsOpens++;
    return false;
  }
}

void main() {
  testWidgets('decline and status recovery never request permission', (
    tester,
  ) async {
    final gateway = FakeGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          permissionStatusFacadeProvider.overrideWithValue(
            PermissionStatusFacade(gateway),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RolePermissionsRoute(isMain: true),
                  ),
                ),
                child: const Text('Open permissions'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open permissions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(gateway.requests, 0);
    gateway.result = PermissionState.permanentlyDenied;
    await tester.tap(find.text('Open permissions'));
    await tester.pumpAndSettle();
    expect(find.text('Permanently denied'), findsOneWidget);
    expect(find.text('Allow notifications'), findsNothing);
    await tester.tap(find.text('Open app settings'));
    await tester.pumpAndSettle();
    expect(gateway.settingsOpens, 1);
    expect(find.text('Could not open Settings.'), findsOneWidget);
    gateway.result = PermissionState.unknown;
    await tester.tap(find.text('Refresh status'));
    await tester.pumpAndSettle();
    expect(find.text('Unknown'), findsOneWidget);
    expect(find.text('Allow notifications'), findsNothing);
    gateway.result = PermissionState.granted;
    await tester.tap(find.text('Refresh status'));
    await tester.pumpAndSettle();
    expect(find.text('Granted'), findsOneWidget);
    expect(gateway.requests, 0);
  });

  for (final language in ['en', 'tr']) {
    testWidgets('Main requests only on explicit action ($language)', (
      tester,
    ) async {
      final gateway = FakeGateway();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            permissionStatusFacadeProvider.overrideWithValue(
              PermissionStatusFacade(gateway),
            ),
          ],
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const RolePermissionsRoute(isMain: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.requests, 0);
      expect(
        find.text(language == 'tr' ? 'İzin verilmedi' : 'Denied'),
        findsOneWidget,
      );
      await tester.tap(
        find.text(
          language == 'tr' ? 'Bildirimlere izin ver' : 'Allow notifications',
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.requests, 1);
      expect(
        find.text(language == 'tr' ? 'İzin verildi' : 'Granted'),
        findsOneWidget,
      );
    });

    testWidgets('Source is read-only at large text ($language)', (
      tester,
    ) async {
      final gateway = FakeGateway();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            permissionStatusFacadeProvider.overrideWithValue(
              PermissionStatusFacade(gateway),
            ),
          ],
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const RolePermissionsRoute(isMain: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.requests, 0);
      expect(
        find.text(
          language == 'tr' ? 'Bildirimlere izin ver' : 'Allow notifications',
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      final reads = gateway.reads;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(gateway.reads, greaterThan(reads));
    });
  }
}
