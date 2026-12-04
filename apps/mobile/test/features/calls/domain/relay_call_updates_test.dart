import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';

void main() {
  const status = RelayCallStatus(
    sequence: 1,
    callId: 'id',
    status: 'answered',
    observedAt: 123,
    notAfter: 124,
  );
  const info = RelayCallInfo(
    sequence: 1,
    callId: 'id',
    number: null,
    contactName: '',
    observedAt: 123,
    notAfter: 124,
  );
  const rejected = RelayCallRejected(callId: 'id', observedAt: 123);
  test('distinct v1 call payloads round trip with nullable enrichment', () {
    expect(RelayCallStatus.decode(status.encode()).toJson(), status.toJson());
    expect(RelayCallInfo.decode(info.encode()).toJson(), info.toJson());
    expect(
      RelayCallRejected.decode(rejected.encode()).toJson(),
      rejected.toJson(),
    );
    expect({
      RelayCallStatus.messageType,
      RelayCallInfo.messageType,
      RelayCallRejected.messageType,
    }, hasLength(3));
  });
  test('updates require a bounded Source sequence', () {
    for (final (value, decode) in [
      (status.toJson(), RelayCallStatus.decode),
      (info.toJson(), RelayCallInfo.decode),
    ]) {
      for (final sequence in [1, maxCallUpdateSequence]) {
        expect(
          decode(utf8.encode(jsonEncode({...value, 'sequence': sequence}))),
          isNotNull,
        );
      }
      for (final invalid in [
        {...value}..remove('sequence'),
        {...value, 'sequence': 0},
        {...value, 'sequence': -1},
        {...value, 'sequence': maxCallUpdateSequence + 1},
        {...value, 'sequence': 1.0},
        {...value, 'sequence': '1'},
      ]) {
        expect(
          () => decode(utf8.encode(jsonEncode(invalid))),
          throwsFormatException,
        );
      }
      final json = jsonEncode(value);
      expect(
        () => decode(utf8.encode(json.replaceFirst('{', '{"sequence":1,'))),
        throwsFormatException,
      );
    }
    expect(
      () => const RelayCallStatus(
        callId: 'id',
        sequence: 0,
        status: 'ended',
        observedAt: 1,
        notAfter: 2,
      ).encode(),
      throwsFormatException,
    );
  });
  test('status only accepts actual observed transitions', () {
    for (final value in ['answered', 'missed', 'ended']) {
      expect(
        RelayCallStatus.decode(
          RelayCallStatus(
            sequence: 1,
            callId: 'id',
            status: value,
            observedAt: 1,
            notAfter: 2,
          ).encode(),
        ).status,
        value,
      );
    }
    for (final value in ['ringing', 'rejected', '', 'other']) {
      expect(
        () => RelayCallStatus(
          sequence: 1,
          callId: 'id',
          status: value,
          observedAt: 1,
          notAfter: 2,
        ).encode(),
        throwsFormatException,
      );
    }
  });

  test(
    'observation updates require canonical purpose and bounded deadline',
    () {
      for (final (value, decode) in [
        (status.toJson(), RelayCallStatus.decode),
        (info.toJson(), RelayCallInfo.decode),
      ]) {
        for (final invalid in [
          {...value, 'purpose': 'smsObservation'},
          {...value}..remove('purpose'),
          {...value, 'notAfter': 123},
          {...value, 'notAfter': 600124},
          {...value, 'notAfter': 8640000000000001},
          {...value, 'notAfter': '124'},
        ]) {
          expect(
            () => decode(utf8.encode(jsonEncode(invalid))),
            throwsFormatException,
          );
        }
        final json = jsonEncode(value);
        for (final duplicate in [
          json.replaceFirst('{', '{"purpose":"callObservation",'),
          json.replaceFirst('{', '{"version":1,'),
          json.replaceFirst('{', '{"notAfter":124,'),
          ' $json',
        ]) {
          expect(() => decode(utf8.encode(duplicate)), throwsFormatException);
        }
      }
    },
  );
  test('schemas reject unknown, missing, invalid and oversized values', () {
    final cases = <(Map<String, Object?>, Object Function(List<int>))>[
      (status.toJson(), RelayCallStatus.decode),
      (info.toJson(), RelayCallInfo.decode),
      (rejected.toJson(), RelayCallRejected.decode),
    ];
    for (final (valid, decode) in cases) {
      for (final invalid in [
        {...valid, 'version': 2},
        {...valid, 'version': 1.0},
        {...valid, 'extra': true},
        {...valid}..remove('callId'),
        {...valid, 'callId': ''},
        {...valid, 'callId': 'x' * 129},
        {...valid, 'observedAt': -1},
        {...valid, 'observedAt': 8640000000000001},
        {...valid, 'observedAt': '123'},
      ]) {
        expect(
          () => decode(utf8.encode(jsonEncode(invalid))),
          throwsFormatException,
        );
      }
      expect(() => decode([255]), throwsFormatException);
      expect(() => decode(List.filled(4097, 32)), throwsFormatException);
    }
    expect(
      () => RelayCallInfo(
        sequence: 1,
        callId: 'id',
        number: 'x' * 129,
        contactName: null,
        observedAt: 0,
        notAfter: 1,
      ).encode(),
      throwsFormatException,
    );
    expect(
      () => RelayCallInfo(
        sequence: 1,
        callId: 'id',
        number: null,
        contactName: 'x' * 257,
        observedAt: 0,
        notAfter: 1,
      ).encode(),
      throwsFormatException,
    );
    expect(
      () => RelayCallInfo.decode(
        utf8.encode(jsonEncode({...info.toJson(), 'number': 42})),
      ),
      throwsFormatException,
    );
  });
}
