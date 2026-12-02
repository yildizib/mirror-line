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
  final states = <PermissionKind, PermissionState>{};
  final sourceRequests = <PermissionKind>[];
  bool requestFails = false;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    reads++;
    return states[kind] ?? result;
  }

  @override
  Future<void> requestSourceNotifications() async =>
      _request(PermissionKind.notifications);

  @override
  Future<void> requestContacts() async => _request(PermissionKind.contacts);

  @override
  Future<void> requestCalls() async => _request(PermissionKind.calls);

  @override
  Future<void> requestSms() async => _request(PermissionKind.sms);

  void _request(PermissionKind kind) {
    sourceRequests.add(kind);
    if (requestFails) throw StateError('request failed');
    states[kind] = PermissionState.granted;
  }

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

    testWidgets('Source actions remain explicit and truthful ($language)', (
      tester,
    ) async {
      final tr = language == 'tr';
      final gateway = FakeGateway()
        ..states.addAll({
          PermissionKind.calls: PermissionState.denied,
          PermissionKind.sms: PermissionState.permanentlyDenied,
          PermissionKind.notifications: PermissionState.unknown,
          PermissionKind.contacts: PermissionState.unavailable,
          PermissionKind.battery: PermissionState.unavailable,
          PermissionKind.appAccess: PermissionState.denied,
        });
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
            home: const RolePermissionsRoute(isMain: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.sourceRequests, isEmpty);
      expect(
        find.text(tr ? 'İzin iste: Telefon' : 'Request permission: Phone'),
        findsOneWidget,
      );
      expect(
        find.text(tr ? 'Ayarları aç: SMS' : 'Open settings: SMS'),
        findsOneWidget,
      );
      expect(
        find.text(
          tr
              ? 'İzin iste: Uygulama bildirimleri'
              : 'Request permission: App notifications',
        ),
        findsNothing,
      );
      expect(
        find.text(tr ? 'İzin iste: Kişiler' : 'Request permission: Contacts'),
        findsNothing,
      );
      await tester.tap(
        find.text(tr ? 'İzin iste: Telefon' : 'Request permission: Phone'),
      );
      await tester.pumpAndSettle();
      expect(gateway.sourceRequests, [PermissionKind.calls]);
      expect(find.text(tr ? 'İzin verildi' : 'Granted'), findsOneWidget);
      await tester.tap(
        find.text(tr ? 'Ayarları aç: SMS' : 'Open settings: SMS'),
      );
      await tester.pumpAndSettle();
      expect(gateway.settingsOpens, 1);
      expect(
        find.text(
          tr
              ? 'İşlem tamamlanamadı. Yeniden dene.'
              : 'Could not complete this action. Try again.',
        ),
        findsOneWidget,
      );
      expect(gateway.sourceRequests, [PermissionKind.calls]);
      gateway.states[PermissionKind.sms] = PermissionState.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.text(tr ? 'Ayarları aç: SMS' : 'Open settings: SMS'),
        findsNothing,
      );
      expect(
        find.text(
          tr
              ? 'İşlem tamamlanamadı. Yeniden dene.'
              : 'Could not complete this action. Try again.',
        ),
        findsNothing,
      );
      final listenerAction = find.text(
        tr ? 'Bildirim erişimini incele' : 'Review notification access',
      );
      await tester.ensureVisible(listenerAction);
      await tester.tap(listenerAction);
      await tester.pumpAndSettle();
      expect(gateway.accessSettingsOpens, 1);
      expect(gateway.sourceRequests, [PermissionKind.calls]);
      gateway.states[PermissionKind.contacts] = PermissionState.denied;
      gateway.requestFails = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      final contacts = find.text(
        tr ? 'İzin iste: Kişiler' : 'Request permission: Contacts',
      );
      await tester.ensureVisible(contacts);
      await tester.tap(contacts);
      await tester.pumpAndSettle();
      expect(gateway.sourceRequests, [
        PermissionKind.calls,
        PermissionKind.contacts,
      ]);
      final failure = find.text(
        tr
            ? 'İşlem tamamlanamadı. Yeniden dene.'
            : 'Could not complete this action. Try again.',
      );
      expect(failure, findsOneWidget);
      expect(
        find.ancestor(
          of: failure,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.liveRegion == true,
          ),
        ),
        findsOneWidget,
      );
      gateway.states[PermissionKind.contacts] = PermissionState.granted;
      final refresh = find.text(tr ? 'Durumu yenile' : 'Refresh status');
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(failure, findsNothing);
      expect(
        find.text(tr ? 'İzin iste: Kişiler' : 'Request permission: Contacts'),
        findsNothing,
      );
      final settings = find.text(
        tr ? 'Uygulama ayarlarını aç' : 'Open app settings',
      );
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      final settingsFailure = find.text(
        tr ? 'Ayarlar açılamadı.' : 'Could not open Settings.',
      );
      expect(settingsFailure, findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(settingsFailure, findsNothing);
      expect(
        find.textContaining(
          tr
              ? 'verilerin aktarıldığı anlamına gelmez'
              : 'does not mean a feature is active or data is being forwarded',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Source status can be refreshed ($language)', (tester) async {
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
