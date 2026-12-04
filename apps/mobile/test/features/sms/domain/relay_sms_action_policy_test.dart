import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_action_policy.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  RelaySmsOutgoingPayload action({int? timestamp, String body = 'hello'}) =>
      RelaySmsOutgoingPayload(
        id: 'sms',
        address: '+1555',
        contactName: '',
        body: body,
        threadId: '',
        timestamp: timestamp ?? now.millisecondsSinceEpoch,
      );
  SmsActionContext context({
    String type = RelaySmsOutgoingPayload.messageType,
    String user = 'account',
    String device = 'source',
    String senderUser = 'account',
    String sender = 'main',
    String recipientUser = 'account',
    String recipient = 'source',
    String senderRole = 'MAIN',
    String recipientRole = 'SOURCE',
    bool verified = true,
    bool current = true,
    bool trusted = true,
    bool consent = true,
    bool capable = true,
  }) => SmsActionContext(
    signedMessageType: type,
    sessionUserId: user,
    sessionDeviceId: device,
    senderUserId: senderUser,
    senderDeviceId: sender,
    recipientUserId: recipientUser,
    recipientDeviceId: recipient,
    senderRole: senderRole,
    recipientRole: recipientRole,
    verifiedEnvelope: verified,
    sessionCurrent: current,
    pairedAndTrusted: trusted,
    explicitSmsConsent: consent,
    capabilityAvailable: capable,
  );
  bool allow(
    SmsActionContext c, {
    RelaySmsOutgoingPayload? value,
    Duration age = const Duration(minutes: 1),
    Duration future = Duration.zero,
  }) => allowsSmsAction(
    action: value ?? action(),
    context: c,
    now: now,
    maxAge: age,
    futureTolerance: future,
  );

  test(
    'only a verified current same-account Main to Source trusted and consented action is admitted',
    () {
      expect(allow(context()), isTrue);
      for (final invalid in [
        context(verified: false),
        context(current: false),
        context(trusted: false),
        context(consent: false),
        context(capable: false),
        context(type: RelaySmsIncomingPayload.messageType),
        context(senderRole: 'SOURCE'),
        context(recipientRole: 'MAIN'),
        context(user: ''),
        context(device: ''),
        context(sender: ''),
        context(sender: 'source'),
        context(senderUser: 'other'),
        context(recipientUser: 'other'),
        context(recipient: 'other'),
      ]) {
        expect(allow(invalid), isFalse);
      }
      const defaults = SmsActionContext(
        signedMessageType: RelaySmsOutgoingPayload.messageType,
        sessionUserId: 'account',
        sessionDeviceId: 'source',
        senderUserId: 'account',
        senderDeviceId: 'main',
        recipientUserId: 'account',
        recipientDeviceId: 'source',
        senderRole: 'MAIN',
        recipientRole: 'SOURCE',
      );
      expect(allow(defaults), isFalse);
    },
  );
  test(
    'caller-defined freshness bounds and payload validation fail closed',
    () {
      expect(
        allow(
          context(),
          value: action(
            timestamp: now
                .subtract(const Duration(minutes: 1))
                .millisecondsSinceEpoch,
          ),
        ),
        isTrue,
      );
      expect(
        allow(
          context(),
          value: action(
            timestamp: now
                .subtract(const Duration(minutes: 1, milliseconds: 1))
                .millisecondsSinceEpoch,
          ),
        ),
        isFalse,
      );
      expect(
        allow(
          context(),
          value: action(
            timestamp: now
                .add(const Duration(milliseconds: 1))
                .millisecondsSinceEpoch,
          ),
        ),
        isFalse,
      );
      expect(
        allow(
          context(),
          value: action(
            timestamp: now
                .add(const Duration(seconds: 1))
                .millisecondsSinceEpoch,
          ),
          future: const Duration(seconds: 1),
        ),
        isTrue,
      );
      expect(allow(context(), age: Duration.zero), isFalse);
      expect(allow(context(), future: const Duration(seconds: -1)), isFalse);
      expect(allow(context(), value: action(body: '')), isFalse);
    },
  );
}
