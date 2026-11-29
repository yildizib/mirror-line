import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  const reasons = <String, (String, String)>{
    'VALIDATION_FAILED': ('Doğrulama başarısız', 'Validation failed'),
    'AUTH_INVALID_CREDENTIALS': (
      'Giriş bilgileri geçersiz',
      'Invalid credentials',
    ),
    'AUTH_FORBIDDEN': ('İşleme izin verilmedi', 'Action not permitted'),
    'AUTH_SESSION_EXPIRED': ('Oturumun süresi doldu', 'Session expired'),
    'DEVICE_REVOKED': ('Cihaz erişimi kaldırıldı', 'Device access revoked'),
    'DEVICE_NOT_FOUND': ('Cihaz bulunamadı', 'Device not found'),
    'DEVICE_LIMIT_REACHED': ('Cihaz sınırına ulaşıldı', 'Device limit reached'),
    'DEVICE_ROLE_CONFLICT': ('Cihaz rolü uyuşmazlığı', 'Device role conflict'),
    'PAIRING_STATE_INVALID': (
      'Eşleştirme durumu geçersiz',
      'Invalid pairing state',
    ),
    'PAIRING_CODE_USED': (
      'Eşleştirme kodu kullanılmış',
      'Pairing code already used',
    ),
    'PAIRING_CODE_INVALID': (
      'Eşleştirme kodu geçersiz',
      'Invalid pairing code',
    ),
    'PAIRING_CODE_EXPIRED': (
      'Eşleştirme kodunun süresi doldu',
      'Pairing code expired',
    ),
    'PAIRING_PROOF_INVALID': (
      'Eşleştirme doğrulaması geçersiz',
      'Invalid pairing proof',
    ),
    'PAIRING_NOT_FOUND': ('Eşleştirme bulunamadı', 'Pairing not found'),
    'SERVICE_UNAVAILABLE': ('Hizmet kullanılamıyor', 'Service unavailable'),
    'SIGN_OUT': ('Çıkış yapıldı', 'Signed out'),
    'USER_REVOKED': ('Kullanıcı tarafından sonlandırıldı', 'Revoked by user'),
    'SECURITY_INVALIDATION': (
      'Güvenlik nedeniyle geçersiz kılındı',
      'Invalidated for security',
    ),
    'EXPIRED': ('Süresi doldu', 'Expired'),
    'RELAY_POLICY_REJECTED': (
      'İletim politikası reddetti',
      'Rejected by relay policy',
    ),
    'REPLAY_CONFLICT': ('Tekrar isteği uyuşmazlığı', 'Replay conflict'),
    'KEY_VERSION_INVALID': ('Anahtar sürümü geçersiz', 'Invalid key version'),
    'KEY_ROTATION_CONFLICT': (
      'Anahtar yenileme uyuşmazlığı',
      'Key rotation conflict',
    ),
    'KEY_ROTATION_NOT_DUE': (
      'Anahtar yenileme zamanı gelmedi',
      'Key rotation not due',
    ),
    'KEY_CONTINUITY_INVALID': (
      'Anahtar sürekliliği geçersiz',
      'Invalid key continuity',
    ),
    'KEY_ACK_NOT_REQUIRED': (
      'Anahtar onayı gerekmiyor',
      'Key acknowledgment not required',
    ),
    'KEY_RECOVERY_REQUIRED': (
      'Anahtar kurtarma gerekiyor',
      'Key recovery required',
    ),
    'KEY_ACK_INVALID': ('Anahtar onayı geçersiz', 'Invalid key acknowledgment'),
    'KEY_ROTATION_NOT_FOUND': (
      'Anahtar yenileme bulunamadı',
      'Key rotation not found',
    ),
  };
  final instant = DateTime.utc(2025, 1, 2, 12);

  for (final locale in ['en', 'tr']) {
    testWidgets('renders safe localized reasons in $locale at narrow width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> render(String? reason) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: SecurityActivityScreen(
              state: SecurityListState.populated,
              events: [
                SecurityActivityPresentation(
                  kind: SecurityActivityKind.pairingRejected,
                  occurredAt: instant,
                  reasonCode: reason,
                  correlationId: '11111111-1111-4111-8111-111111111111',
                ),
              ],
              onRetry: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      for (final entry in reasons.entries) {
        await render(entry.key);
        expect(
          find.textContaining(locale == 'tr' ? entry.value.$1 : entry.value.$2),
          findsOneWidget,
        );
        expect(find.textContaining(entry.key), findsNothing);
      }
      await render('PRIVATE_SENTINEL arbitrary secret');
      expect(find.textContaining('PRIVATE_SENTINEL'), findsNothing);
      expect(
        find.textContaining(
          locale == 'tr' ? 'Neden kullanılamıyor' : 'Reason unavailable',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          locale == 'tr' ? 'Eşleştirme reddedildi' : 'Pairing rejected',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('11111111-1111-4111-8111-111111111111'),
        findsOneWidget,
      );
      final context = tester.element(find.byType(SecurityActivityScreen));
      expect(
        find.textContaining(localActivityTime(context, instant)),
        findsOneWidget,
      );
      await render(null);
      expect(
        find.textContaining(
          locale == 'tr' ? 'Neden kullanılamıyor' : 'Reason unavailable',
        ),
        findsNothing,
      );
    });
  }
}
