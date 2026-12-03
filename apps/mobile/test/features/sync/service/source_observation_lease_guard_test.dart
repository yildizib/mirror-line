import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/service/source_observation_lease_guard.dart';

void main() {
  const scope = PurposeScope('user', 'source', 'main', 'private');
  final start = DateTime.utc(2026);
  test(
    'guard binds purpose target message and captured lease across regrant',
    () async {
      final consent = SourcePurposeConsentService((_) async => scope);
      addTearDown(consent.dispose);
      consent.foreground(true);
      await consent.grant(SourcePurpose.callObservation);
      var now = start;
      final guard = SourceObservationLeaseGuard(
        consent: consent,
        lease: consent.capture(SourcePurpose.callObservation)!,
        notAfter: start.add(const Duration(minutes: 1)),
        clock: () => now,
      );
      Future<bool> check({
        String type = RelayCallObservation.messageType,
        String peer = 'main',
        String? id,
      }) =>
          guard.authorize(messageType: type, peerDeviceId: peer, messageId: id);
      expect(await check(), isTrue);
      expect(await check(type: RelaySmsIncomingPayload.messageType), isFalse);
      expect(await check(peer: 'other'), isFalse);
      expect(await check(id: 'one'), isTrue);
      bool admission(
        String id, {
        String type = RelayCallObservation.messageType,
        String peer = 'main',
      }) => guard.admissionCurrent(
        messageId: id,
        messageType: type,
        peerDeviceId: peer,
      );
      expect(admission('one'), isTrue);
      expect(admission('two'), isFalse);
      expect(
        admission('one', type: RelaySmsIncomingPayload.messageType),
        isFalse,
      );
      expect(admission('one', peer: 'other'), isFalse);
      expect(await check(id: 'two'), isFalse);
      expect(await check(), isFalse);
      expect(await check(id: 'one'), isTrue);
      consent.withdraw(SourcePurpose.callObservation);
      expect(admission('one'), isFalse);
      await consent.grant(SourcePurpose.callObservation);
      expect(admission('one'), isFalse);
      expect(await check(id: 'one'), isFalse);
      final fresh = SourceObservationLeaseGuard(
        consent: consent,
        lease: consent.capture(SourcePurpose.callObservation)!,
        notAfter: start.add(const Duration(minutes: 1)),
        clock: () => now,
      );
      now = start.add(const Duration(minutes: 1));
      expect(
        await fresh.authorize(
          messageType: RelayCallObservation.messageType,
          peerDeviceId: 'main',
        ),
        isFalse,
      );
    },
  );
  test(
    'expiry or withdrawal during asynchronous validation fails closed',
    () async {
      Completer<PurposeScope?>? pending;
      final consent = SourcePurposeConsentService(
        (_) => pending?.future ?? Future.value(scope),
      );
      addTearDown(consent.dispose);
      consent.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      var now = start;
      final guard = SourceObservationLeaseGuard(
        consent: consent,
        lease: consent.capture(SourcePurpose.smsObservation)!,
        notAfter: start.add(const Duration(seconds: 1)),
        clock: () => now,
      );
      pending = Completer<PurposeScope?>();
      final check = guard.authorize(
        messageType: RelaySmsIncomingPayload.messageType,
        peerDeviceId: 'main',
        messageId: 'sms',
      );
      now = start.add(const Duration(seconds: 1));
      pending.complete(scope);
      expect(await check, isFalse);
    },
  );
}
