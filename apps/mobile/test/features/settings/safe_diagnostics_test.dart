import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/ui_service/connection_status_provider.dart';
import 'package:mirrorline/features/settings/ui/legacy_connection_copy.dart';
import 'package:mirrorline/l10n/app_localizations_en.dart';

void main() {
  test('connection errors never include untrusted detail', () {
    const secret =
        'token password key proof plaintext ciphertext '
        '192.0.2.1:1234 /Users/example/private';
    final l = AppLocalizationsEn();
    for (final code in LegacyConnectionError.values) {
      final text = connectionErrorText(l, code, secret);
      expect(text, connectionErrorText(l, code, null));
      expect(text, isNot(contains(secret)));
    }
  });

  test('each discovery state has a unique fixed diagnostic code', () {
    final codes = LegacyDiscovery.values.map(discoveryDiagnosticCode).toSet();
    expect(codes, hasLength(LegacyDiscovery.values.length));
    expect(
      codes.every((code) => RegExp(r'^DISCOVERY_[A-Z_]+$').hasMatch(code)),
      isTrue,
    );
  });
}
