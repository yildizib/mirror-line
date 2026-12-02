import 'package:mirrorline/features/settings/service/foreground_relay_service.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/ui/foreground_notification_relay_route.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Settings implements SettingsController {
  int failures = 0;
  bool empty = false;
  @override
  Future<WatchedAppsLoadResult> loadWatchedApps() async {
    if (failures-- > 0) {
      return const WatchedAppsLoadResult(WatchedAppsLoadStatus.failed);
    }
    if (empty) {
      return const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded, []);
    }
    return const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded, [
      SettingsInstalledApp(packageName: 'a', appName: 'App A'),
      SettingsInstalledApp(packageName: 'b', appName: 'App B'),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Coordinator implements NotificationRelayCoordinator {
  int discardCount = 0;
  int sent = 0;
  int retries = 0;
  bool held = true;
  @override
  Future<bool> hasRetryableHeld() async => held;
  @override
  Future<int> flushHeld() async {
    retries++;
    return sent;
  }

  @override
  Future<NotificationRelayScope?> scopeFor(String packageName) async =>
      NotificationRelayScope(
        userId: 'user',
        deviceId: 'source',
        peerId: 'main',
        sessionCurrent: () async => true,
      );
  @override
  Future<void> discardHeld() async {
    discardCount++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final locale in ['en', 'tr']) {
    testWidgets(
      'explicit app selection and start revoke on background ($locale)',
      (tester) async {
        final coordinator = _Coordinator();
        final container = ProviderContainer(
          overrides: [
            selectedPackagesServiceProvider.overrideWith((ref) => {'a', 'b'}),
            selectedPackagesReadyProvider.overrideWith((ref) async {}),
            settingsControllerProvider.overrideWith((ref) => _Settings()),
            notificationRelayCoordinatorProvider.overrideWith(
              (ref) async => coordinator,
            ),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const ForegroundNotificationRelayRoute(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final consent = container.read(foregroundNotificationConsentProvider);
        expect(consent.active, isFalse);
        final start = find.widgetWithText(
          FilledButton,
          locale == 'tr'
              ? 'Ön plan aktarımını başlat'
              : 'Start foreground relay',
        );
        expect(tester.widget<FilledButton>(start).onPressed, isNull);
        await tester.tap(find.text('App A'));
        await tester.pump();
        expect(consent.active, isFalse);
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(consent.active, isTrue);
        expect(consent.selectedPackage, 'a');
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pumpAndSettle();
        expect(consent.active, isFalse);
        expect(coordinator.discardCount, greaterThan(0));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(consent.active, isFalse);
      },
    );
  }
  testWidgets(
    'loading failure retries, then relay failure remains until an actual send',
    (tester) async {
      final settings = _Settings()..failures = 1;
      final coordinator = _Coordinator();
      final container = ProviderContainer(
        overrides: [
          selectedPackagesServiceProvider.overrideWith((ref) => {'a'}),
          selectedPackagesReadyProvider.overrideWith((ref) async {}),
          settingsControllerProvider.overrideWith((ref) => settings),
          notificationRelayCoordinatorProvider.overrideWith(
            (ref) async => coordinator,
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ForegroundNotificationRelayRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Foreground relay is unavailable. Check the selection and connection.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App A'));
      await tester.pump();
      await tester.tap(find.text('Start foreground relay'));
      await tester.pumpAndSettle();
      final consent = container.read(foregroundNotificationConsentProvider);
      consent.reportInspectionFailure();
      await tester.pump();
      expect(
        find.text(
          'Could not check the status of waiting notifications. Stopping the relay attempts to discard unsent data.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      consent.reportNotQueued();
      consent.setHeld(true);
      await tester.pump();
      expect(
        find.text(
          'This notification could not be prepared. It was not saved for retry. Check your connection and pairing, then wait for a new notification.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(coordinator.retries, 1);
      expect(
        find.text(
          'This notification could not be prepared. It was not saved for retry. Check your connection and pairing, then wait for a new notification.',
        ),
        findsOneWidget,
      );
      coordinator.sent = 1;
      coordinator.held = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This notification could not be prepared. It was not saved for retry. Check your connection and pairing, then wait for a new notification.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('Stop foreground relay'));
      await tester.pumpAndSettle();
      expect(consent.active, isFalse);
      expect(coordinator.discardCount, greaterThan(0));
    },
  );

  for (final language in ['en', 'tr']) {
    testWidgets('inspection failure is announced truthfully $language', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          selectedPackagesServiceProvider.overrideWith((ref) => {'a'}),
          selectedPackagesReadyProvider.overrideWith((ref) async {}),
          settingsControllerProvider.overrideWith((ref) => _Settings()),
          notificationRelayCoordinatorProvider.overrideWith(
            (ref) async => _Coordinator(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ForegroundNotificationRelayRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('App A'));
      await tester.pump();
      await tester.tap(
        find.text(
          language == 'tr'
              ? 'Ön plan aktarımını başlat'
              : 'Start foreground relay',
        ),
      );
      await tester.pumpAndSettle();
      container
          .read(foregroundNotificationConsentProvider)
          .reportInspectionFailure();
      await tester.pump();
      final message = language == 'tr'
          ? 'Bekleyen bildirimlerin durumu kontrol edilemedi. Aktarımı durdurmak gönderilmemiş verileri silmeyi dener.'
          : 'Could not check the status of waiting notifications. Stopping the relay attempts to discard unsent data.';
      expect(find.text(message), findsOneWidget);
      expect(
        tester.getSemantics(find.text(message)),
        matchesSemantics(isLiveRegion: true, label: message),
      );
      semantics.dispose();
    });
  }

  testWidgets('empty selected applications cannot start relay', (tester) async {
    final settings = _Settings()..empty = true;
    final container = ProviderContainer(
      overrides: [
        selectedPackagesServiceProvider.overrideWith((ref) => <String>{}),
        selectedPackagesReadyProvider.overrideWith((ref) async {}),
        settingsControllerProvider.overrideWith((ref) => settings),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ForegroundNotificationRelayRoute(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('First select an app in Selected apps.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start foreground relay'),
          )
          .onPressed,
      isNull,
    );
  });
}
