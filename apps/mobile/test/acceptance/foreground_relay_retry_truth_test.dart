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
  @override
  Future<WatchedAppsLoadResult> loadWatchedApps() async =>
      const WatchedAppsLoadResult(WatchedAppsLoadStatus.loaded, [
        SettingsInstalledApp(packageName: 'a', appName: 'App A'),
      ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Coordinator implements NotificationRelayCoordinator {
  int retries = 0;
  int discards = 0;
  int result = 0;
  bool held = false;
  @override
  Future<int> flushHeld() async {
    retries++;
    return result;
  }

  @override
  Future<bool> hasRetryableHeld() async => held;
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
    discards++;
    held = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets('foreground failure stages and retry remain truthful $language', (
      tester,
    ) async {
      final tr = language == 'tr';
      final coordinator = _Coordinator();
      final container = ProviderContainer(
        overrides: [
          selectedPackagesServiceProvider.overrideWith((ref) => {'a'}),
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
            locale: Locale(language),
            theme: buildMirrorLineTheme(Brightness.light),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const ForegroundNotificationRelayRoute(),
          ),
        ),
      );
      final semantics = tester.ensureSemantics();
      await tester.pumpAndSettle();
      await tester.tap(find.text('App A'));
      await tester.pump();
      await tester.tap(
        find.text(tr ? 'Ön plan aktarımını başlat' : 'Start foreground relay'),
      );
      await tester.pumpAndSettle();
      final consent = container.read(foregroundNotificationConsentProvider);
      expect(consent.active, isTrue);
      expect(
        find.text(
          tr
              ? 'Durdurmak gönderilmemiş bildirimleri silmeyi dener. Zaten gönderilenler geri alınamaz.'
              : 'Stopping attempts to discard unsent notifications. Already sent items cannot be recalled.',
        ),
        findsOneWidget,
      );
      consent.reportNotQueued();
      await tester.pump();
      expect(
        find.text(
          tr
              ? 'Bu bildirim hazırlanamadı ve yeniden denemek için kaydedilmedi. Bağlantıyı ve eşleştirmeyi kontrol edip yeni bir bildirim bekle.'
              : 'This notification could not be prepared. It was not saved for retry. Check your connection and pairing, then wait for a new notification.',
        ),
        findsOneWidget,
      );
      expect(find.text(tr ? 'Yeniden dene' : 'Retry'), findsNothing);
      expect(coordinator.retries, 0);
      coordinator.held = true;
      consent.setHeld(true);
      await tester.pump();
      expect(
        find.text(
          tr
              ? 'Gönderim tamamlanmadı veya doğrulanamadı. Bildirim bu cihazda şifreli bekliyor; bağlantı sağlandığında bu ekran açıkken yeniden dene.'
              : 'Sending has not completed or could not be confirmed. The notification is waiting encrypted on this device; retry when connected while this screen is open.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(
          find.text(
            tr
                ? 'Gönderim tamamlanmadı veya doğrulanamadı. Bildirim bu cihazda şifreli bekliyor; bağlantı sağlandığında bu ekran açıkken yeniden dene.'
                : 'Sending has not completed or could not be confirmed. The notification is waiting encrypted on this device; retry when connected while this screen is open.',
          ),
        ),
        matchesSemantics(
          isLiveRegion: true,
          label: tr
              ? 'Gönderim tamamlanmadı veya doğrulanamadı. Bildirim bu cihazda şifreli bekliyor; bağlantı sağlandığında bu ekran açıkken yeniden dene.'
              : 'Sending has not completed or could not be confirmed. The notification is waiting encrypted on this device; retry when connected while this screen is open.',
        ),
      );
      await tester.ensureVisible(find.text(tr ? 'Yeniden dene' : 'Retry'));
      await tester.tap(find.text(tr ? 'Yeniden dene' : 'Retry'));
      await tester.pumpAndSettle();
      expect(coordinator.retries, 1);
      expect(find.text(tr ? 'Yeniden dene' : 'Retry'), findsOneWidget);
      expect(consent.active, isTrue);
      coordinator.result = 1;
      await tester.tap(find.text(tr ? 'Yeniden dene' : 'Retry'));
      await tester.pumpAndSettle();
      expect(coordinator.retries, 2);
      expect(find.text(tr ? 'Yeniden dene' : 'Retry'), findsOneWidget);
      expect(
        find.textContaining(tr ? 'teslim edildi' : 'delivered'),
        findsNothing,
      );
      await tester.ensureVisible(
        find.text(tr ? 'Ön plan aktarımını durdur' : 'Stop foreground relay'),
      );
      await tester.tap(
        find.text(tr ? 'Ön plan aktarımını durdur' : 'Stop foreground relay'),
      );
      await tester.pumpAndSettle();
      expect(consent.active, isFalse);
      expect(consent.hasHeld, isFalse);
      expect(consent.notQueued, isFalse);
      expect(coordinator.discards, greaterThan(0));
      semantics.dispose();
    });
  }
}
