import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets('Source explicit consent and unavailable state ($language)', (
      tester,
    ) async {
      var available = true;
      final service = SourcePurposeConsentService(
        (_) async =>
            available ? const PurposeScope('u', 's', 'm', 'fingerprint') : null,
      )..foreground(true);
      addTearDown(service.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePurposeConsentServiceProvider.overrideWithValue(service),
            permissionStatusProvider(false).overrideWith((ref) async => {}),
          ],
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const RolePermissionsRoute(isMain: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'tr'
              ? 'Onaylar yalnızca uygulama açıkken geçerlidir. Sunucu üzerinden çağrı ve SMS aktarımı henüz etkin değil.'
              : 'Consent lasts only while the app is in the foreground. Server-based call and SMS forwarding is not yet enabled.',
        ),
        findsOneWidget,
      );
      final grant = find.text(language == 'tr' ? 'Onay ver' : 'Grant consent');
      await tester.ensureVisible(grant.first);
      await tester.tap(grant.first);
      await tester.pumpAndSettle();
      expect(service.granted(SourcePurpose.callObservation), true);
      expect(service.granted(SourcePurpose.smsObservation), false);
      final withdraw = find.text(
        language == 'tr' ? 'Onayı geri çek' : 'Withdraw consent',
      );
      await tester.tap(withdraw);
      await tester.pumpAndSettle();
      expect(service.granted(SourcePurpose.callObservation), false);
      available = false;
      await tester.tap(grant.first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'tr'
              ? 'Onay şu anda kullanılamıyor. İzinleri, bağlantıyı ve güveni kontrol et.'
              : 'Consent is unavailable. Check permissions, connection and trust.',
        ),
        findsOneWidget,
      );
    });
  }
}
