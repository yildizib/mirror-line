import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/settings/ui/reliability_settings_route.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class _Permissions implements PermissionGateway {
  int requests = 0;
  int appInfo = 0;
  Future<PlatformActionResult> Function()? action;
  @override
  Future<PlatformActionResult> requestIgnoreBatteryOptimizations() {
    requests++;
    return action?.call() ?? Future.value(PlatformActionResult.opened);
  }

  @override
  Future<PlatformActionResult> openAppInfoSettings() {
    appInfo++;
    return action?.call() ?? Future.value(PlatformActionResult.opened);
  }

  @override
  Future<bool> isBatteryOptimizationIgnored() async => false;
  @override
  Future<bool> requestNotifications() async => false;
}

class _Native implements SettingsNativeOperations {
  int opens = 0;
  Future<PlatformActionResult> Function()? action;
  @override
  Future<PlatformActionResult> openAutoStartSettings() {
    opens++;
    return action?.call() ?? Future.value(PlatformActionResult.opened);
  }

  @override
  Future<bool> hasKnownAutoStartSettings() async => true;
  @override
  Future<bool> hasKnownBatterySaverSettings() async => false;
  @override
  Future<PlatformActionResult> openBatterySaverSettings() async =>
      PlatformActionResult.unavailable;
  @override
  Future<PlatformActionResult> openNotificationListenerSettings() async =>
      PlatformActionResult.unavailable;
}

void main() {
  Future<void> show(
    WidgetTester tester, {
    required Future<ReliabilityStatus> Function() load,
    required _Permissions permissions,
    required _Native native,
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reliabilityStatusProvider.overrideWith((ref) => load()),
          settingsControllerProvider.overrideWith(
            (ref) => SettingsController(
              ref,
              permissions: permissions,
              native: native,
              capabilities: const PlatformCapabilities(
                platform: TargetPlatform.android,
                isWeb: false,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          locale: locale,
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('tr')],
          home: const ReliabilitySettingsRoute(),
        ),
      ),
    );
  }

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets(
      'loading, retry and unavailable status ${locale.languageCode}',
      (tester) async {
        final pending = Completer<ReliabilityStatus>();
        var reads = 0;
        await show(
          tester,
          locale: locale,
          permissions: _Permissions(),
          native: _Native(),
          load: () {
            reads++;
            if (reads == 1) return pending.future;
            return Future.value(
              const ReliabilityStatus(
                battery: PermissionState.unavailable,
                autoStartAvailable: false,
                androidSupported: false,
              ),
            );
          },
        );
        expect(find.byType(ApprovedSkeleton), findsOneWidget);
        pending.completeError(StateError('failed'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(locale.languageCode == 'tr' ? 'Yeniden dene' : 'Retry'),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            locale.languageCode == 'tr' ? 'Kullanılamıyor' : 'Unavailable',
          ),
          findsNWidgets(2),
        );
        expect(
          find.text(
            locale.languageCode == 'tr' ? 'İzin iste' : 'Request permission',
          ),
          findsNothing,
        );
        expect(
          find.text(
            locale.languageCode == 'tr'
                ? 'Cihaz ayarlarını aç'
                : 'Open device settings',
          ),
          findsNothing,
        );
      },
    );
  }

  testWidgets(
    'actions report failure, retry and refresh after resume without assuming success',
    (tester) async {
      final permissions = _Permissions();
      final native = _Native();
      final pending = Completer<PlatformActionResult>();
      permissions.action = () => pending.future;
      var reads = 0;
      var battery = PermissionState.denied;
      await show(
        tester,
        permissions: permissions,
        native: native,
        load: () async {
          reads++;
          return ReliabilityStatus(
            battery: battery,
            autoStartAvailable: true,
            androidSupported: true,
          );
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('Battery optimization is on'), findsOneWidget);
      await tester.tap(find.text('Request permission'));
      await tester.pump();
      expect(permissions.requests, 1);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Refresh'))
            .onPressed,
        isNull,
      );
      pending.complete(PlatformActionResult.failed);
      await tester.pumpAndSettle();
      expect(
        find.text('Couldn’t open battery settings. Try again.'),
        findsOneWidget,
      );
      permissions.action = () async => PlatformActionResult.opened;
      await tester.tap(find.text('Request permission'));
      await tester.pumpAndSettle();
      expect(permissions.requests, 2);
      expect(find.text('Battery optimization is on'), findsOneWidget);
      expect(
        find.text('Couldn’t open battery settings. Try again.'),
        findsNothing,
      );
      native.action = () => Future.error(StateError('native failure'));
      await tester.ensureVisible(find.text('Open device settings'));
      await tester.tap(find.text('Open device settings'));
      await tester.pumpAndSettle();
      expect(
        find.text('Couldn’t open device settings. Try again.'),
        findsOneWidget,
      );
      final beforeResume = reads;
      battery = PermissionState.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, greaterThan(beforeResume));
      expect(find.text('Battery optimization is off'), findsOneWidget);
      expect(find.text('Request permission'), findsNothing);
    },
  );

  testWidgets('unknown battery opens app info and remains unknown', (
    tester,
  ) async {
    final permissions = _Permissions();
    await show(
      tester,
      permissions: permissions,
      native: _Native(),
      load: () async => const ReliabilityStatus(
        battery: PermissionState.unknown,
        autoStartAvailable: false,
        androidSupported: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(permissions.appInfo, 1);
    expect(find.text('Status unknown'), findsOneWidget);
    expect(
      find.text('No known settings screen for this device'),
      findsOneWidget,
    );
  });

  testWidgets('denied battery request reports no change in Turkish', (
    tester,
  ) async {
    final permissions = _Permissions()
      ..action = (() async => PlatformActionResult.denied);
    await show(
      tester,
      locale: const Locale('tr'),
      permissions: permissions,
      native: _Native(),
      load: () async => const ReliabilityStatus(
        battery: PermissionState.denied,
        autoStartAvailable: false,
        androidSupported: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('İzin iste'));
    await tester.pumpAndSettle();

    expect(permissions.requests, 1);
    expect(find.text('Pil optimizasyonu etkin'), findsOneWidget);
    expect(
      find.text('Pil optimizasyonu muafiyeti etkinleştirilmedi.'),
      findsOneWidget,
    );
    expect(find.text('Pil optimizasyonu devre dışı'), findsNothing);
  });
}
