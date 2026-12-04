import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_observation_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_native_route_service.dart';

class _Sms implements SmsFacade {
  int recorded = 0;
  int lan = 0;
  @override
  Future<SmsMessage> recordNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
  }) async {
    recorded++;
    return SmsMessage(
      id: id,
      threadId: '',
      address: '',
      body: 'hello',
      encrypted: '',
      direction: 'incoming',
      status: 'received',
      timestamp: now,
      createdAt: now,
    );
  }

  @override
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? beforeSend,
  }) async {
    lan++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Relay implements EncryptedRelayFacade {
  @override
  String get ownerUserId => 'user';
  @override
  String get ownerDeviceId => 'source';
  bool fail = false;
  bool failSend = false;
  bool rowMissing = false;
  void Function()? afterEnqueue;
  int queued = 0, sent = 0;
  RelaySmsIncomingPayload? payload;
  @override
  Future<String> enqueue({
    required String peerDeviceId,
    required String messageType,
    required List<int> plaintext,
    Future<void> Function()? beforeStore,
    CallSmsAuthorization? authorizeCallSms,
    bool Function({
      required String messageId,
      required String messageType,
      required String peerDeviceId,
    })?
    admissionCurrent,
  }) async {
    if (fail) throw StateError('server unavailable');
    payload = RelaySmsIncomingPayload.decode(plaintext);
    queued++;
    afterEnqueue?.call();
    return 'queued-id';
  }

  @override
  Future<bool> flushObservation({
    required String messageId,
    required String messageType,
    required String peerDeviceId,
    required CallSmsAuthorization authorize,
  }) async {
    if (!await authorize(
      messageType: messageType,
      peerDeviceId: peerDeviceId,
      messageId: messageId,
    )) {
      throw StateError('authorization withdrawn');
    }
    sent++;
    if (failSend) throw StateError('POST failed');
    return !rowMissing;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'records once, queues explicitly and never falls back to LAN on failure',
    () async {
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      addTearDown(consent.dispose);
      consent.foreground(true);
      expect(await consent.grant(SourcePurpose.smsObservation), isTrue);
      final lease = consent.capture(SourcePurpose.smsObservation)!;
      final sms = _Sms();
      final relay = _Relay();
      final now = DateTime.now();
      final outbox = SourceObservationOutboxService(
        relay: relay,
        consent: consent,
        clock: () => now,
      );
      final service = SourceSmsObservationService(sms: sms, outbox: outbox);
      relay.fail = true;
      await expectLater(
        service.recordAndEnqueue({}, id: 'one', now: now, lease: lease),
        throwsStateError,
      );
      expect(sms.recorded, 1);
      expect(sms.lan, 0);
      expect(relay.sent, 0);
      relay.fail = false;
      final id = await service.recordAndEnqueue(
        {},
        id: 'two',
        now: now,
        lease: lease,
      );
      expect(id, 'queued-id');
      expect(relay.queued, 1);
      expect(relay.sent, 0);
      expect(relay.payload!.timestamp, now.millisecondsSinceEpoch);
      expect(
        relay.payload!.notAfter,
        now.millisecondsSinceEpoch + RelaySmsIncomingPayload.maxValidityMs,
      );
      relay.failSend = true;
      await expectLater(service.retry(id), throwsStateError);
      expect(sms.lan, 0);
      relay.failSend = false;
      expect(await service.retry(id), isTrue);
      expect(relay.sent, 2);
      expect(sms.lan, 0);
    },
  );
  test('withdrawal blocks admission and queued retry without LAN', () async {
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'session'),
    );
    addTearDown(consent.dispose);
    consent.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    final oldLease = consent.capture(SourcePurpose.smsObservation)!;
    final sms = _Sms();
    final relay = _Relay();
    final now = DateTime.now();
    final service = SourceSmsObservationService(
      sms: sms,
      outbox: SourceObservationOutboxService(
        relay: relay,
        consent: consent,
        clock: () => now,
      ),
    );
    consent.withdraw(SourcePurpose.smsObservation);
    await expectLater(
      service.recordAndEnqueue({}, id: 'old', now: now, lease: oldLease),
      throwsStateError,
    );
    expect(sms.recorded, 1);
    expect(relay.queued, 0);
    expect(sms.lan, 0);
    await consent.grant(SourcePurpose.smsObservation);
    final lease = consent.capture(SourcePurpose.smsObservation)!;
    final id = await service.recordAndEnqueue(
      {},
      id: 'new',
      now: now,
      lease: lease,
    );
    expect(relay.queued, 1);
    expect(relay.sent, 0);
    consent.withdraw(SourcePurpose.smsObservation);
    await expectLater(service.retry(id), throwsStateError);
    expect(relay.sent, 0);
    expect(sms.lan, 0);
  });
  test(
    'native server route records and targets one post without LAN fallback',
    () async {
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      addTearDown(consent.dispose);
      consent.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      final sms = _Sms();
      final relay = _Relay();
      final now = DateTime.now();
      final route = SourceSmsNativeRouteService(
        (current) => SourceSmsObservationService(
          sms: sms,
          outbox: SourceObservationOutboxService(
            relay: relay,
            consent: consent,
            clock: () => now,
            additionalCurrent: current,
          ),
        ),
      );
      await route.send(
        {},
        id: 'one',
        now: now,
        lease: consent.capture(SourcePurpose.smsObservation)!,
        current: () => true,
      );
      expect((sms.recorded, relay.queued, relay.sent, sms.lan), (1, 1, 1, 0));
      relay.failSend = true;
      await expectLater(
        route.send(
          {},
          id: 'two',
          now: now,
          lease: consent.capture(SourcePurpose.smsObservation)!,
          current: () => true,
        ),
        throwsStateError,
      );
      expect((sms.recorded, relay.queued, relay.sent, sms.lan), (2, 2, 2, 0));
      relay.failSend = false;
      relay.rowMissing = true;
      await expectLater(
        route.send(
          {},
          id: 'three',
          now: now,
          lease: consent.capture(SourcePurpose.smsObservation)!,
          current: () => true,
        ),
        throwsStateError,
      );
      expect((sms.recorded, relay.queued, relay.sent, sms.lan), (3, 3, 3, 0));
    },
  );
  test('epoch loss after enqueue blocks targeted POST', () async {
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'session'),
    );
    addTearDown(consent.dispose);
    consent.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    var current = true;
    final sms = _Sms();
    final relay = _Relay()..afterEnqueue = () => current = false;
    final now = DateTime.now();
    final route = SourceSmsNativeRouteService(
      (guard) => SourceSmsObservationService(
        sms: sms,
        outbox: SourceObservationOutboxService(
          relay: relay,
          consent: consent,
          clock: () => now,
          additionalCurrent: guard,
        ),
      ),
    );
    await expectLater(
      route.send(
        {},
        id: 'fenced',
        now: now,
        lease: consent.capture(SourcePurpose.smsObservation)!,
        current: () => current,
      ),
      throwsStateError,
    );
    expect((sms.recorded, relay.queued, relay.sent, sms.lan), (1, 1, 0, 0));
  });
}
