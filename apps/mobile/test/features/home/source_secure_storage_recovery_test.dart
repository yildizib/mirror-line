import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/ui/source_status_route.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart'
    show syncRecoveryStateProvider, SyncRecoveryState;
import 'package:mirrorline/l10n/app_localizations.dart';

class RecoveryController implements SettingsController {
  int retries = 0;
  @override
  Future<void> retrySecureStorageAccess() async => retries++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final state in [
    SyncRecoveryState.secureStorageAccessCancelled,
    SyncRecoveryState.recoveryFailed,
    SyncRecoveryState.retrying,
  ]) {
    testWidgets('source without peer shows recovery state $state', (
      tester,
    ) async {
      final controller = RecoveryController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsControllerProvider.overrideWithValue(controller),
            syncRecoveryStateProvider.overrideWith((ref) => state),
            sourcePermissionStatusProvider.overrideWith((ref) async => {}),
            sourceMainNameProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SourceStatusRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final expected = switch (state) {
        SyncRecoveryState.secureStorageAccessCancelled =>
          'Secure storage access was cancelled. Retry to resume syncing.',
        SyncRecoveryState.recoveryFailed =>
          'Secure storage access failed. Try again.',
        SyncRecoveryState.retrying => 'Retrying secure storage access...',
        SyncRecoveryState.normal => '',
      };
      expect(find.text(expected), findsOneWidget);
      final retry = find.widgetWithText(
        TextButton,
        'Retry secure storage access',
      );
      expect(
        tester.widget<TextButton>(retry).onPressed == null,
        state == SyncRecoveryState.retrying,
      );
      if (state != SyncRecoveryState.retrying) {
        await tester.tap(retry);
        await tester.pump();
        expect(controller.retries, 1);
      }
    });
  }
}
