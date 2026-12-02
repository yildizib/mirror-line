import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';

void main() {
  const scope = PurposeScope('user', 'source', 'main', 'private-fingerprint');
  test(
    'captured leases are purpose and target bound and independent',
    () async {
      final service = SourcePurposeConsentService((_) async => scope);
      addTearDown(service.dispose);
      expect(service.capture(SourcePurpose.callObservation), isNull);
      service.foreground(true);
      expect(await service.grant(SourcePurpose.callObservation), isTrue);
      expect(await service.grant(SourcePurpose.smsObservation), isTrue);
      final call = service.capture(SourcePurpose.callObservation)!;
      final sms = service.capture(SourcePurpose.smsObservation)!;
      Future<bool> check(
        CapturedSourcePurposeLease lease, {
        SourcePurpose purpose = SourcePurpose.callObservation,
        String user = 'user',
        String source = 'source',
        String main = 'main',
      }) => service.capturedCurrent(
        lease,
        purpose: purpose,
        user: user,
        source: source,
        main: main,
      );
      expect(await check(call), isTrue);
      expect(await check(sms, purpose: SourcePurpose.smsObservation), isTrue);
      expect(await check(call, purpose: SourcePurpose.smsObservation), isFalse);
      expect(await check(call, user: 'other'), isFalse);
      expect(await check(call, source: 'other'), isFalse);
      expect(await check(call, main: 'other'), isFalse);
      service.withdraw(SourcePurpose.callObservation);
      expect(await check(call), isFalse);
      expect(await check(sms, purpose: SourcePurpose.smsObservation), isTrue);
      expect(await service.grant(SourcePurpose.callObservation), isTrue);
      expect(await check(call), isFalse);
      expect(
        await check(service.capture(SourcePurpose.callObservation)!),
        isTrue,
      );
      service.foreground(false);
      expect(await check(sms, purpose: SourcePurpose.smsObservation), isFalse);
    },
  );

  test(
    'withdrawal or changed trusted context during resolver fails closed',
    () async {
      Completer<PurposeScope?>? pending;
      var resolved = scope;
      final service = SourcePurposeConsentService(
        (_) => pending?.future ?? Future.value(resolved),
      );
      addTearDown(service.dispose);
      service.foreground(true);
      expect(await service.grant(SourcePurpose.smsObservation), isTrue);
      final lease = service.capture(SourcePurpose.smsObservation)!;
      pending = Completer<PurposeScope?>();
      final check = service.capturedCurrent(
        lease,
        purpose: SourcePurpose.smsObservation,
        user: 'user',
        source: 'source',
        main: 'main',
      );
      service.withdraw(SourcePurpose.smsObservation);
      pending.complete(scope);
      expect(await check, isFalse);
      pending = null;
      expect(await service.grant(SourcePurpose.smsObservation), isTrue);
      final fresh = service.capture(SourcePurpose.smsObservation)!;
      resolved = const PurposeScope(
        'user',
        'source',
        'other-main',
        'private-fingerprint',
      );
      expect(
        await service.capturedCurrent(
          fresh,
          purpose: SourcePurpose.smsObservation,
          user: 'user',
          source: 'source',
          main: 'main',
        ),
        isFalse,
      );
    },
  );

  test('lease from a different service cannot be used', () async {
    final first = SourcePurposeConsentService((_) async => scope);
    final second = SourcePurposeConsentService((_) async => scope);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    first.foreground(true);
    second.foreground(true);
    await first.grant(SourcePurpose.callObservation);
    await second.grant(SourcePurpose.callObservation);
    final lease = first.capture(SourcePurpose.callObservation)!;
    expect(
      await second.capturedCurrent(
        lease,
        purpose: SourcePurpose.callObservation,
        user: 'user',
        source: 'source',
        main: 'main',
      ),
      isFalse,
    );
  });
}
