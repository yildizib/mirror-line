import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/source_status_route.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    final tr = locale.languageCode == 'tr';
    testWidgets(
      'permission facts and registered Main remain truthful in $locale',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sourcePermissionStatusProvider.overrideWith(
                (ref) async => {
                  SourcePermission.calls: PermissionState.granted,
                  SourcePermission.sms: PermissionState.unknown,
                  SourcePermission.apps: PermissionState.unavailable,
                  SourcePermission.service: PermissionState.granted,
                  SourcePermission.contacts: PermissionState.granted,
                },
              ),
              sourceMainNameProvider.overrideWith((ref) async => 'My Main'),
            ],
            child: MaterialApp(
              locale: locale,
              theme: buildMirrorLineTheme(Brightness.light),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SourceStatusRoute(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            tr ? 'Bazı durumlar bilinmiyor' : 'Some statuses are unknown',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            tr ? 'İletim durumu bilinmiyor.' : 'Forwarding status unknown.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            tr
                ? 'Ana Telefon kayıtlı; bağlantı durumu bilinmiyor.'
                : 'Main registered; connection status unknown.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(tr ? 'İzin verildi' : 'Permission granted'),
          findsWidgets,
        );
        expect(
          find.text(
            tr ? 'İzin durumu bilinmiyor' : 'Permission status unknown',
          ),
          findsOneWidget,
        );
        expect(
          find.text(tr ? 'Eksik özellikleri gör' : 'Review missing features'),
          findsNothing,
        );
        expect(find.text('Source protection is active'), findsNothing);
        expect(find.text('Main Phone is disconnected'), findsNothing);
      },
    );

    testWidgets(
      'multiple denied permissions alone appear in attention in $locale',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sourcePermissionStatusProvider.overrideWith(
                (ref) async => {
                  for (final p in SourcePermission.values)
                    p: p == SourcePermission.apps || p == SourcePermission.calls
                        ? PermissionState.denied
                        : PermissionState.granted,
                },
              ),
              sourceMainNameProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              locale: locale,
              theme: buildMirrorLineTheme(Brightness.light),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SourceStatusRoute(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(tr ? 'Eksik özellikleri gör' : 'Review missing features'),
        );
        await tester.pumpAndSettle();
        final rows = tester
            .widgetList<ApprovedRow>(find.byType(ApprovedRow))
            .toList();
        expect(rows.length, 2);
        expect(rows.every((row) => row.action != null), isTrue);
        expect(
          rows.map((row) => row.title),
          containsAll(
            tr
                ? ['Arama izleme', 'Uygulama bildirimleri']
                : ['Call monitoring', 'App notifications'],
          ),
        );
      },
    );

    testWidgets('listener denial recovers on resume in $locale', (
      tester,
    ) async {
      var apps = PermissionState.denied;
      var opens = 0;
      var reads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePermissionStatusProvider.overrideWith((ref) async {
              reads++;
              return {
                for (final p in SourcePermission.values)
                  p: p == SourcePermission.apps
                      ? apps
                      : PermissionState.granted,
              };
            }),
            sourceMainNameProvider.overrideWith((ref) async => 'My Main'),
            sourceNotificationAccessActionProvider.overrideWithValue(() async {
              opens++;
              return SettingsActionResult.failed;
            }),
          ],
          child: MaterialApp(
            locale: locale,
            theme: buildMirrorLineTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SourceStatusRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My Main'), findsOneWidget);
      await tester.tap(
        find.text(tr ? 'Eksik özellikleri gör' : 'Review missing features'),
      );
      await tester.pumpAndSettle();
      final row = tester.widget<ApprovedRow>(
        find.byWidgetPredicate(
          (w) =>
              w is ApprovedRow &&
              w.title == (tr ? 'Uygulama bildirimleri' : 'App notifications'),
        ),
      );
      expect(row.action, isNotNull);
      await tester.ensureVisible(find.byWidget(row));
      await tester.tap(
        find.descendant(
          of: find.byWidget(row),
          matching: find.text(row.action!),
        ),
      );
      await tester.pump();
      expect(opens, 1);
      expect(
        find.text(
          tr
              ? 'Ayarlar açılamadı. Tekrar dene.'
              : 'Could not open Settings. Try again.',
        ),
        findsOneWidget,
      );
      final retryRow = tester.widget<ApprovedRow>(
        find.byWidgetPredicate(
          (w) =>
              w is ApprovedRow &&
              w.title == (tr ? 'Uygulama bildirimleri' : 'App notifications'),
        ),
      );
      await tester.tap(
        find.descendant(
          of: find.byWidget(retryRow),
          matching: find.text(retryRow.action!),
        ),
      );
      await tester.pump();
      expect(opens, 2);
      apps = PermissionState.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, greaterThanOrEqualTo(2));
      expect(
        find.text(
          tr
              ? 'Şu anda bilinen eksik izin yok.'
              : 'No known denied permissions right now.',
        ),
        findsOneWidget,
      );
      expect(find.byType(ApprovedRow), findsNothing);
      await tester.tap(find.text(tr ? 'Geri' : 'Back'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr ? 'Bazı durumlar bilinmiyor' : 'Some statuses are unknown',
        ),
        findsOneWidget,
      );
      expect(
        find.text(tr ? 'Eksik özellikleri gör' : 'Review missing features'),
        findsNothing,
      );
      expect(find.text('Source protection is active'), findsNothing);
      expect(find.text('Kaynak koruması etkin'), findsNothing);
    });
  }
}
