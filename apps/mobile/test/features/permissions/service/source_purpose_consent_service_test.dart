import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';

void main() {
  const scope = PurposeScope('u', 's', 'm', 'fingerprint');
  test('purposes are independent and foreground withdrawal is final', () async {
    var valid = true;
    final service = SourcePurposeConsentService(
      (_) async => valid ? scope : null,
    );
    addTearDown(service.dispose);
    expect(await service.grant(SourcePurpose.callObservation), false);
    service.foreground(true);
    expect(await service.grant(SourcePurpose.callObservation), true);
    expect(service.granted(SourcePurpose.smsObservation), false);
    expect(await service.grant(SourcePurpose.smsReply), true);
    service.withdraw(SourcePurpose.callObservation);
    expect(service.granted(SourcePurpose.callObservation), false);
    expect(service.granted(SourcePurpose.smsReply), true);
    valid = false;
    expect(
      await service.current(
        SourcePurpose.smsReply,
        leaseGeneration: service.leaseGeneration(SourcePurpose.smsReply)!,
      ),
      false,
    );
    expect(service.granted(SourcePurpose.smsReply), false);
    valid = true;
    expect(await service.grant(SourcePurpose.callReject), true);
    service.foreground(false);
    service.foreground(true);
    expect(service.granted(SourcePurpose.callReject), false);
  });
  test('late grant cannot survive withdrawal or session change', () async {
    final pending = Completer<PurposeScope?>();
    final service = SourcePurposeConsentService((_) => pending.future);
    addTearDown(service.dispose);
    service.foreground(true);
    final result = service.grant(SourcePurpose.smsObservation);
    service.withdrawAll();
    pending.complete(scope);
    expect(await result, false);
    expect(service.granted(SourcePurpose.smsObservation), false);
  });
  test(
    'changed scope invalidates a grant and exceptions fail closed',
    () async {
      var current = scope;
      var fail = false;
      final service = SourcePurposeConsentService((_) async {
        if (fail) throw StateError('unavailable');
        return current;
      });
      addTearDown(service.dispose);
      service.foreground(true);
      expect(await service.grant(SourcePurpose.smsObservation), true);
      current = const PurposeScope('u', 's', 'other-main', 'fingerprint');
      expect(
        await service.current(
          SourcePurpose.smsObservation,
          leaseGeneration: service.leaseGeneration(
            SourcePurpose.smsObservation,
          )!,
        ),
        false,
      );
      fail = true;
      expect(await service.grant(SourcePurpose.callReject), false);
    },
  );
  test('simultaneous grants fail closed for superseded request', () async {
    final first = Completer<PurposeScope?>();
    final second = Completer<PurposeScope?>();
    final service = SourcePurposeConsentService(
      (purpose) => purpose == SourcePurpose.callObservation
          ? first.future
          : second.future,
    );
    addTearDown(service.dispose);
    service.foreground(true);
    final a = service.grant(SourcePurpose.callObservation);
    final b = service.grant(SourcePurpose.smsObservation);
    first.complete(scope);
    second.complete(scope);
    expect(await a, false);
    expect(await b, true);
    expect(service.granted(SourcePurpose.callObservation), false);
  });
  test('old generation cannot use a newly granted lease', () async {
    final service = SourcePurposeConsentService((_) async => scope);
    addTearDown(service.dispose);
    service.foreground(true);
    await service.grant(SourcePurpose.smsReply);
    final previous = service.leaseGeneration(SourcePurpose.smsReply)!;
    service.withdraw(SourcePurpose.smsReply);
    await service.grant(SourcePurpose.smsReply);
    expect(
      await service.current(SourcePurpose.smsReply, leaseGeneration: previous),
      false,
    );
    expect(service.granted(SourcePurpose.smsReply), true);
  });
  test('withdraw after disposal is harmless', () {
    final service = SourcePurposeConsentService((_) async => scope);
    service.dispose();
    expect(
      () => service.withdraw(SourcePurpose.callObservation),
      returnsNormally,
    );
  });
}
