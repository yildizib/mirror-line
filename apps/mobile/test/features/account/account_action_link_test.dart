import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/domain/account_action_link.dart';

void main() {
  final origin = Uri.parse('https://mirrorline.example:443');
  final token = List.filled(43, 'a').join();

  test('accepts only configured-origin account action links', () {
    for (final (path, kind) in [
      ('verify-email', AccountActionKind.verifyEmail),
      ('reset-password', AccountActionKind.resetPassword),
    ]) {
      final link = AccountActionLink.parse(
        Uri.parse('https://mirrorline.example/v1/auth/$path#$token'),
        serverOrigin: origin,
      );
      expect(link?.kind, kind);
      expect(link?.token, token);
    }
  });

  test('rejects untrusted origins, unexpected paths and malformed codes', () {
    for (final url in [
      'https://other.example/v1/auth/verify-email#$token',
      'http://mirrorline.example/v1/auth/verify-email#$token',
      'https://mirrorline.example:444/v1/auth/verify-email#$token',
      'https://user@mirrorline.example/v1/auth/verify-email#$token',
      'https://mirrorline.example/v1/auth/verify-email?success=true#$token',
      'https://mirrorline.example/v1/auth/verify-email?token=$token',
      'https://mirrorline.example/v1/auth/verify-email/extra#$token',
      'https://mirrorline.example/v1/auth/verify-email#short',
      'https://mirrorline.example/v1/auth/verify-email',
      'mirrorline://mirrorline.example/v1/auth/verify-email#$token',
    ]) {
      expect(
        AccountActionLink.parse(Uri.parse(url), serverOrigin: origin),
        isNull,
        reason: 'Only the configured origin and exact action are trusted.',
      );
    }
  });
}
