import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';

void main() {
  Map<String, Object?> message() => {
    'version': 1,
    'id': 'sms-1',
    'address': '+1555',
    'contactName': '',
    'body': 'hello',
    'threadId': '',
    'timestamp': 123,
  };
  List<int> bytes(Map<String, Object?> value) => utf8.encode(jsonEncode(value));

  test(
    'incoming and outgoing preserve fields and have distinct message types',
    () {
      final incoming = RelaySmsIncomingPayload.decode(bytes(message()));
      final outgoing = RelaySmsOutgoingPayload.decode(bytes(message()));
      expect(
        RelaySmsIncomingPayload.decode(incoming.encode()).toJson(),
        message(),
      );
      expect(
        RelaySmsOutgoingPayload.decode(outgoing.encode()).toJson(),
        message(),
      );
      expect(
        RelaySmsIncomingPayload.messageType,
        isNot(RelaySmsOutgoingPayload.messageType),
      );
      expect(
        RelaySmsStatusPayload.messageType,
        isNot(RelaySmsIncomingPayload.messageType),
      );
    },
  );

  test(
    'strict schema rejects malformed, missing, extra, oversized and invalid UTF-8 values',
    () {
      for (final patch in [
        {'version': 2},
        {'version': 1.0},
        {'extra': true},
        {'id': ''},
        {'contactName': null},
        {'body': 'x' * 4097},
        {'threadId': 'x' * 257},
        {'timestamp': -1},
        {'timestamp': 8640000000000001},
        {'timestamp': 1.5},
      ]) {
        for (final decode in [
          RelaySmsIncomingPayload.decode,
          RelaySmsOutgoingPayload.decode,
        ]) {
          expect(
            () => decode(bytes({...message(), ...patch})),
            throwsFormatException,
            reason: '$patch',
          );
        }
      }
      final missing = message()..remove('threadId');
      expect(
        () => RelaySmsIncomingPayload.decode(bytes(missing)),
        throwsFormatException,
      );
      expect(
        () => RelaySmsIncomingPayload.decode([0xff]),
        throwsFormatException,
      );
      expect(
        () => RelaySmsIncomingPayload.decode(List.filled(6001, 65)),
        throwsFormatException,
      );
      expect(
        () => RelaySmsOutgoingPayload.decode(bytes({...message(), 'body': ''})),
        throwsFormatException,
      );
      expect(
        () => RelaySmsOutgoingPayload.decode(
          bytes({...message(), 'address': ''}),
        ),
        throwsFormatException,
      );
      expect(
        RelaySmsIncomingPayload.decode(bytes({...message(), 'body': ''})).body,
        isEmpty,
      );
    },
  );

  test('incoming SMS preserves empty native sender and body', () {
    final input = {...message(), 'address': '', 'body': ''};
    final payload = RelaySmsIncomingPayload.decode(bytes(input));
    expect(RelaySmsIncomingPayload.decode(payload.encode()).toJson(), input);
  });

  test(
    'encode applies validation and UTF-8 byte limit as well as field limits',
    () {
      const bad = RelaySmsOutgoingPayload(
        id: '',
        address: '+1',
        contactName: '',
        body: 'x',
        threadId: '',
        timestamp: 1,
      );
      expect(bad.encode, throwsFormatException);
      final unicode = RelaySmsIncomingPayload(
        id: 'id',
        address: '+1',
        contactName: '',
        body: '界' * 2100,
        threadId: '',
        timestamp: 1,
      );
      expect(unicode.encode, throwsFormatException);
    },
  );

  test('only sent and failed terminal statuses are valid', () {
    for (final status in RelaySmsStatus.values) {
      final result = RelaySmsStatusPayload(id: 'sms-1', status: status);
      expect(RelaySmsStatusPayload.decode(result.encode()).status, status);
    }
    for (final invalid in ['pending', '', null, 1]) {
      expect(
        () => RelaySmsStatusPayload.decode(
          bytes({'version': 1, 'id': 'sms-1', 'status': invalid}),
        ),
        throwsFormatException,
      );
    }
    expect(
      () => RelaySmsStatusPayload.decode(
        bytes({'version': 1, 'id': '', 'status': 'sent'}),
      ),
      throwsFormatException,
    );
    expect(
      () => RelaySmsStatusPayload.decode(
        bytes({'version': 1, 'id': 'x', 'status': 'sent', 'extra': true}),
      ),
      throwsFormatException,
    );
  });
}
