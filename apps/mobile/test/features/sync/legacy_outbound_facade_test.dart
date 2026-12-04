import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/base/outbox/queue_service.dart';
import 'package:mirrorline/features/sync/facade/legacy_outbound_facade.dart';

class _Queue implements QueueService {
  final calls = <(String, String)>[];
  Completer<void>? gate;
  bool fail = false;
  @override
  Future<void> enqueue(String type, String payload) async {
    calls.add((type, payload));
    await gate?.future;
    if (fail) throw StateError('queue failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('successful send keeps the exact payload and does not queue', () async {
    final queue = _Queue();
    final payload = <String, dynamic>{'body': 'hello', 'n': 2};
    final facade = LegacyOutboundFacade(
      send: (type, body) async {
        expect(type, 'sms_incoming');
        expect(identical(body, payload), isTrue);
        return true;
      },
      queue: queue,
    );
    expect(await facade.sendOrQueue('sms_incoming', payload), isTrue);
    expect(queue.calls, isEmpty);
  });

  test('failed send waits for one enqueue before reporting queued', () async {
    final queue = _Queue()..gate = Completer<void>();
    final order = <String>[];
    final facade = LegacyOutboundFacade(
      send: (type, body) async {
        order.add('send');
        return false;
      },
      queue: queue,
      onQueued: (_) => order.add('queued'),
    );
    var completed = false;
    final pending = facade
        .sendOrQueue('notification_mirrored', {'text': 'hello'})
        .then((value) {
          completed = true;
          return value;
        });
    await Future<void>.delayed(Duration.zero);
    expect(order, ['send']);
    expect(queue.calls, [('notification_mirrored', '{"text":"hello"}')]);
    expect(completed, isFalse);
    queue.gate!.complete();
    expect(await pending, isFalse);
    expect(order, ['send', 'queued']);
  });

  test('send and queue failures propagate without a false result', () async {
    final queue = _Queue();
    final sendError = StateError('send failed');
    final failedSend = LegacyOutboundFacade(
      send: (_, _) async => throw sendError,
      queue: queue,
    );
    await expectLater(
      failedSend.sendOrQueue('call_incoming', {}),
      throwsA(same(sendError)),
    );
    expect(queue.calls, isEmpty);
    queue.fail = true;
    var logged = false;
    final failedQueue = LegacyOutboundFacade(
      send: (_, _) async => false,
      queue: queue,
      onQueued: (_) => logged = true,
    );
    await expectLater(
      failedQueue.sendOrQueue('call_incoming', {}),
      throwsStateError,
    );
    expect(queue.calls, hasLength(1));
    expect(logged, isFalse);
  });
  test(
    'withdrawal during failed native send prevents new LAN queue admission',
    () async {
      final queue = _Queue();
      final started = Completer<void>();
      final sent = Completer<bool>();
      var current = true;
      final facade = LegacyOutboundFacade(
        send: (_, _) {
          started.complete();
          return sent.future;
        },
        queue: queue,
      );
      final operation = facade.sendOrQueue(
        'sms_incoming',
        {},
        current: () => current,
      );
      await started.future;
      current = false;
      sent.complete(false);
      expect(await operation, isFalse);
      expect(queue.calls, isEmpty);
    },
  );
}
