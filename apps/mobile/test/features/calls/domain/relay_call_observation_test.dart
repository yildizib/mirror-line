import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  RelayCallObservation observation({int? at}) => RelayCallObservation(
    callId: 'call-1',
    number: '',
    contactName: '',
    observedAt: at ?? now.millisecondsSinceEpoch,
    notAfter: (at ?? now.millisecondsSinceEpoch) + 600000,
  );
  CallObservationContext context({
    String type = RelayCallObservation.messageType,
    String senderRole = 'SOURCE',
    String recipientRole = 'MAIN',
    String user = 'user',
    String senderUser = 'user',
    String recipientUser = 'user',
    String sessionDevice = 'main',
    String sender = 'source',
    String recipient = 'main',
    bool verified = true,
    bool session = true,
    bool trust = true,
    bool consent = true,
    bool capability = true,
  }) => CallObservationContext(
    signedMessageType: type,
    sessionUserId: user,
    sessionDeviceId: sessionDevice,
    senderUserId: senderUser,
    senderDeviceId: sender,
    recipientUserId: recipientUser,
    recipientDeviceId: recipient,
    senderRole: senderRole,
    recipientRole: recipientRole,
    verifiedEnvelope: verified,
    sessionCurrent: session,
    pairedAndTrusted: trust,
    explicitCallConsent: consent,
    capabilityAvailable: capability,
  );
  bool allowed(
    RelayCallObservation value,
    CallObservationContext ctx, {
    Duration age = const Duration(minutes: 2),
    Duration future = const Duration(seconds: 30),
  }) => allowsCallObservation(
    observation: value,
    context: ctx,
    now: now,
    maxAge: age,
    futureTolerance: future,
  );

  test('incoming requires canonical sequence zero', () {
    final value = observation().toJson();
    expect(RelayCallObservation.decode(observation().encode()).sequence, 0);
    for (final invalid in [
      {...value}..remove('sequence'),
      {...value, 'sequence': 1},
      {...value, 'sequence': -1},
      {...value, 'sequence': 0.0},
      {...value, 'sequence': '0'},
    ]) {
      expect(
        () => RelayCallObservation.decode(utf8.encode(jsonEncode(invalid))),
        throwsFormatException,
      );
    }
    final duplicate = jsonEncode(value).replaceFirst('{', '{"sequence":0,');
    expect(
      () => RelayCallObservation.decode(utf8.encode(duplicate)),
      throwsFormatException,
    );
    expect(
      () => const RelayCallObservation(
        callId: 'id',
        number: '',
        contactName: '',
        observedAt: 1,
        notAfter: 2,
        sequence: 1,
      ).encode(),
      throwsFormatException,
    );
  });
  test('security inputs default to denial', () {
    const missingProof = CallObservationContext(
      signedMessageType: RelayCallObservation.messageType,
      sessionUserId: 'user',
      sessionDeviceId: 'main',
      senderUserId: 'user',
      senderDeviceId: 'source',
      recipientUserId: 'user',
      recipientDeviceId: 'main',
      senderRole: 'SOURCE',
      recipientRole: 'MAIN',
    );
    expect(allowed(observation(), missingProof), isFalse);
  });

  test('round trips an observation with unavailable caller information', () {
    final decoded = RelayCallObservation.decode(observation().encode());
    expect(decoded.toJson(), observation().toJson());
  });
  test('rejects repeated fields and noncanonical JSON', () {
    final json = utf8.decode(observation().encode());
    for (final duplicate in [
      '"version":1,',
      '"purpose":"callObservation",',
      '"notAfter":1,',
    ]) {
      expect(
        () => RelayCallObservation.decode(
          utf8.encode(json.replaceFirst('{', '{$duplicate')),
        ),
        throwsFormatException,
      );
    }
    expect(
      () => RelayCallObservation.decode(
        utf8.encode(json.replaceFirst('{', '{ ')),
      ),
      throwsFormatException,
    );
    expect(
      RelayCallObservation.decode(observation().encode()).toJson(),
      observation().toJson(),
    );
  });
  test('strict decoding rejects malformed, unbounded and unknown data', () {
    final valid = observation().toJson();
    final invalid = <Object>[
      {...valid, 'version': 2},
      {...valid, 'version': 1.0},
      {...valid, 'extra': true},
      {...valid}..remove('number'),
      {...valid, 'callId': ''},
      {...valid, 'callId': 'x' * 129},
      {...valid, 'number': 'x' * 129},
      {...valid, 'contactName': 'x' * 257},
      {...valid, 'observedAt': -1},
      {...valid, 'observedAt': 8640000000000001},
      {...valid, 'observedAt': '1'},
      {...valid, 'purpose': 'smsObservation'},
      {...valid, 'notAfter': valid['observedAt']},
      {...valid, 'notAfter': (valid['observedAt'] as int) + 600001},
      {...valid, 'notAfter': 'bad'},
    ];
    for (final value in invalid) {
      expect(
        () => RelayCallObservation.decode(utf8.encode(jsonEncode(value))),
        throwsFormatException,
      );
    }
    expect(() => RelayCallObservation.decode([255]), throwsFormatException);
    expect(
      () => RelayCallObservation.decode(List.filled(4097, 32)),
      throwsFormatException,
    );
    expect(
      () => const RelayCallObservation(
        callId: '',
        number: '',
        contactName: '',
        observedAt: 0,
        notAfter: (0) + 600000,
      ).encode(),
      throwsFormatException,
    );
  });
  test(
    'requires every authenticated identity, trust and consent condition',
    () {
      expect(allowed(observation(), context()), isTrue);
      final rejected = [
        context(type: 'mirrorline.notification.v1'),
        context(senderRole: 'MAIN'),
        context(recipientRole: 'SOURCE'),
        context(user: ''),
        context(senderUser: 'other'),
        context(recipientUser: 'other'),
        context(sessionDevice: 'other'),
        context(sender: ''),
        context(recipient: ''),
        context(sender: 'main'),
        context(verified: false),
        context(session: false),
        context(trust: false),
        context(consent: false),
        context(capability: false),
      ];
      for (final value in rejected) {
        expect(allowed(observation(), value), isFalse);
      }
    },
  );
  test('explicit freshness bounds are inclusive and reject invalid policy', () {
    expect(
      allowed(
        observation(
          at: now.subtract(const Duration(minutes: 2)).millisecondsSinceEpoch,
        ),
        context(),
      ),
      isTrue,
    );
    expect(
      allowed(
        observation(
          at: now
              .subtract(const Duration(minutes: 2, milliseconds: 1))
              .millisecondsSinceEpoch,
        ),
        context(),
      ),
      isFalse,
    );
    expect(
      allowed(
        observation(
          at: now.add(const Duration(seconds: 30)).millisecondsSinceEpoch,
        ),
        context(),
      ),
      isTrue,
    );
    expect(
      allowed(
        observation(
          at: now
              .add(const Duration(seconds: 30, milliseconds: 1))
              .millisecondsSinceEpoch,
        ),
        context(),
      ),
      isFalse,
    );
    expect(allowed(observation(), context(), age: Duration.zero), isFalse);
    expect(
      allowed(observation(), context(), future: const Duration(seconds: -1)),
      isFalse,
    );
  });
}
