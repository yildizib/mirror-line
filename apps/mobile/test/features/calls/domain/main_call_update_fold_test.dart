import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/main_call_update_fold.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';

const incoming = RelayCallObservation(
  callId: 'call',
  number: 'old',
  contactName: 'old name',
  observedAt: 100,
  notAfter: 200,
);
RelayCallStatus status(int sequence, String value, {String callId = 'call'}) =>
    RelayCallStatus(
      callId: callId,
      sequence: sequence,
      status: value,
      observedAt: 100,
      notAfter: 200,
    );
RelayCallInfo info(
  int sequence, {
  String? number,
  String? name,
  String callId = 'call',
}) => RelayCallInfo(
  callId: callId,
  sequence: sequence,
  number: number,
  contactName: name,
  observedAt: 100,
  notAfter: 200,
);

Iterable<List<T>> permutations<T>(List<T> values) sync* {
  if (values.isEmpty) {
    yield [];
  } else {
    for (var i = 0; i < values.length; i++) {
      for (final tail in permutations([...values]..removeAt(i))) {
        yield [values[i], ...tail];
      }
    }
  }
}

void main() {
  test('every arrival order folds by sequence and enriches after terminal', () {
    final updates = <Object>[
      status(1, 'answered'),
      info(2, number: 'new'),
      status(3, 'ended'),
      info(4, number: '', name: 'new name'),
    ];
    for (final ordering in permutations(updates)) {
      final result = foldMainCallUpdates(incoming, ordering);
      expect(
        (result.callId, result.number, result.contactName, result.status),
        ('call', '', 'new name', 'ended'),
      );
    }
  });

  test('Source sequence, not observed time, controls field updates', () {
    const earlierSequence = RelayCallInfo(
      callId: 'call',
      sequence: 1,
      number: 'first',
      contactName: null,
      observedAt: 150,
      notAfter: 200,
    );
    const laterSequence = RelayCallInfo(
      callId: 'call',
      sequence: 2,
      number: 'second',
      contactName: null,
      observedAt: 100,
      notAfter: 200,
    );
    expect(
      foldMainCallUpdates(incoming, [laterSequence, earlierSequence]).number,
      'second',
    );
  });

  test('null fields retain latest value and same update is idempotent', () {
    final a = info(1, number: 'first');
    final result = foldMainCallUpdates(incoming, [info(2, name: 'name'), a, a]);
    expect(
      (result.number, result.contactName, result.status),
      ('first', 'name', 'ringing'),
    );
  });

  test('requires a contiguous prefix while accepting exact duplicates', () {
    expect(
      () => foldMainCallUpdates(incoming, [info(2)]),
      throwsFormatException,
    );
    expect(
      () => foldMainCallUpdates(incoming, [info(3), info(1)]),
      throwsFormatException,
    );
    final first = info(1, number: 'first');
    final second = info(2, name: 'second');
    for (final ordering in permutations([first, second, first])) {
      final result = foldMainCallUpdates(incoming, ordering);
      expect((result.number, result.contactName), ('first', 'second'));
    }
    expect(foldMainCallUpdates(incoming, []).status, 'ringing');
  });

  test('all valid status paths and repeated status are accepted', () {
    for (final path in <List<String>>[
      ['answered'],
      ['missed'],
      ['ended'],
      ['answered', 'ended'],
      ['answered', 'answered', 'ended', 'ended'],
      ['missed', 'missed'],
    ]) {
      final result = foldMainCallUpdates(incoming, [
        for (var i = 0; i < path.length; i++) status(i + 1, path[i]),
      ]);
      expect(result.status, path.last);
    }
  });

  test('contradictory transitions fail regardless of arrival order', () {
    for (final path in <List<String>>[
      ['answered', 'missed'],
      ['missed', 'answered'],
      ['missed', 'ended'],
      ['ended', 'answered'],
      ['ended', 'missed'],
    ]) {
      final updates = [
        for (var i = 0; i < path.length; i++) status(i + 1, path[i]),
      ];
      for (final ordering in permutations(updates)) {
        expect(
          () => foldMainCallUpdates(incoming, ordering),
          throwsFormatException,
        );
      }
    }
  });

  test('accepts 64 entries and rejects 65 including duplicates', () {
    final updates = [for (var i = 1; i <= 64; i++) info(i, number: '$i')];
    expect(foldMainCallUpdates(incoming, updates).number, '64');
    expect(
      () => foldMainCallUpdates(incoming, [...updates, info(65)]),
      throwsFormatException,
    );
    expect(
      () => foldMainCallUpdates(incoming, [...updates, updates.first]),
      throwsFormatException,
    );
  });

  test('checkpoint batches equal one-shot fold in all update orders', () {
    final updates = <Object>[
      status(1, 'answered'),
      info(2, number: 'new'),
      status(3, 'ended'),
      info(4, name: ''),
    ];
    final expected = foldMainCallUpdates(incoming, updates);
    for (var split = 0; split <= updates.length; split++) {
      for (final first in permutations(updates.sublist(0, split))) {
        for (final second in permutations(updates.sublist(split))) {
          final checkpoint = advanceMainCallFold(
            beginMainCallFold(incoming),
            first,
          );
          final result = advanceMainCallFold(checkpoint, second);
          expect(result.lastSequence, 4);
          expect(
            (
              result.state.callId,
              result.state.number,
              result.state.contactName,
              result.state.status,
            ),
            (
              expected.callId,
              expected.number,
              expected.contactName,
              expected.status,
            ),
          );
        }
      }
    }
  });

  test(
    'checkpoint rejects gaps, overlap, foreign scope and contradictions',
    () {
      final checkpoint = advanceMainCallFold(beginMainCallFold(incoming), [
        status(1, 'missed'),
        info(2, number: '123'),
      ]);
      for (final updates in <List<Object>>[
        [info(4)],
        [info(2)],
        [status(3, 'ended')],
        [info(3, callId: 'other')],
        [info(3), info(3, number: 'different')],
        [for (var i = 3; i <= 67; i++) info(i)],
      ]) {
        expect(
          () => advanceMainCallFold(checkpoint, updates),
          throwsFormatException,
        );
      }
      expect(checkpoint.lastSequence, 2);
      expect(
        (checkpoint.state.status, checkpoint.state.number),
        ('missed', '123'),
      );
      final enriched = advanceMainCallFold(checkpoint, [info(3, name: '')]);
      expect(
        (
          enriched.lastSequence,
          enriched.state.status,
          enriched.state.contactName,
        ),
        (3, 'missed', ''),
      );
    },
  );

  test('checkpoint allows bounded batches beyond one snapshot', () {
    final first = advanceMainCallFold(beginMainCallFold(incoming), [
      for (var i = 1; i <= 64; i++) info(i, number: '$i'),
    ]);
    final next = advanceMainCallFold(first, [info(65, name: 'later')]);
    expect((first.lastSequence, first.state.number), (64, '64'));
    expect(
      (next.lastSequence, next.state.number, next.state.contactName),
      (65, '64', 'later'),
    );
    final unchanged = advanceMainCallFold(next, []);
    expect((unchanged.lastSequence, unchanged.state.status), (65, 'ringing'));
  });

  test('conflicting sequence, mismatched call and invalid DTO fail closed', () {
    for (final updates in <List<Object>>[
      [status(1, 'answered'), status(1, 'ended')],
      [status(1, 'answered'), info(1, number: 'x')],
      [status(1, 'answered', callId: 'other')],
      [info(1, callId: 'other')],
      [status(0, 'ended')],
      [status(1, 'unknown')],
      [Object()],
    ]) {
      expect(
        () => foldMainCallUpdates(incoming, updates),
        throwsFormatException,
      );
    }
    expect(
      () => foldMainCallUpdates(
        const RelayCallObservation(
          callId: 'call',
          number: '',
          contactName: '',
          observedAt: 100,
          notAfter: 200,
          sequence: 1,
        ),
        [],
      ),
      throwsFormatException,
    );
  });
}
