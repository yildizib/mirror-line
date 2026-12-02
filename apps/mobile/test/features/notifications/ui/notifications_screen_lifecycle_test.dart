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

void main() {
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
