import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/notifications/ui/notifications_screen.dart';
import 'package:mirrorline/features/notifications/ui_service/foreground_notification_check_controller.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_group_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Checker extends ForegroundNotificationCheckController {
  _Checker(super.ref);
  @override
  Future<void> check() async {
    received = 2;
    hasMore = true;
    notifyListeners();
  }
}

class _FailingChecker extends ForegroundNotificationCheckController {
  _FailingChecker(super.ref);
  @override
  Future<void> check() async {
    failed = true;
    notifyListeners();
  }
}

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets('partial failure is announced truthfully $language', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationGroupsPaginatedProvider.overrideWith(
              (ref) => NotificationGroupPaginated(ref),
            ),
            foregroundNotificationCheckControllerProvider.overrideWith(
              (ref) => _FailingChecker(ref),
            ),
          ],
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(body: NotificationsScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.text(
          language == 'tr'
              ? 'Yeni etkinlikleri kontrol et'
              : 'Check for new activity',
        ),
      );
      await tester.pump();
      final message = language == 'tr'
          ? 'Kontrol tamamlanamadı. Kaydedilen etkinlikler yine de görünebilir.'
          : 'The check could not be completed. Saved activity may still appear.';
      expect(find.text(message), findsOneWidget);
      expect(
        tester.getSemantics(find.text(message)),
        matchesSemantics(isLiveRegion: true, label: message),
      );
      semantics.dispose();
    });
  }
  testWidgets('unmounting notifications invalidates foreground silently', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationGroupsPaginatedProvider.overrideWith(
            (ref) => NotificationGroupPaginated(ref),
          ),
        ],
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: NotificationsScreen()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Check for new activity'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
  testWidgets('partial check reports saved count and suggests checking again', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationGroupsPaginatedProvider.overrideWith(
            (ref) => NotificationGroupPaginated(ref),
          ),
          foregroundNotificationCheckControllerProvider.overrideWith(
            (ref) => _Checker(ref),
          ),
        ],
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: NotificationsScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Check for new activity'));
    await tester.pump();
    expect(find.text('2 new activity items saved'), findsOneWidget);
    expect(
      find.text('More updates may be available. Check again.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
