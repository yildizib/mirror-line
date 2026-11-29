import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/sync/base/reconnect_scheduler.dart';

void main() {
  for (final terminal in ['connected', 'invalidate', 'dispose']) {
    testWidgets('late failure cannot retry after $terminal', (tester) async {
      final pending = Completer<bool>();
      var calls = 0;
      final scheduler = ReconnectScheduler(
        logger: Logger(level: Level.off),
        onReconnect: (_, _) {
          calls++;
          return pending.future;
        },
        getPeerIp: () => '192.168.1.8',
        getPeerPort: () => 45678,
      );
      addTearDown(scheduler.dispose);
      scheduler.scheduleReconnect();
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 1);
      switch (terminal) {
        case 'connected':
          scheduler.markConnected();
        case 'invalidate':
          scheduler.invalidate();
        case 'dispose':
          scheduler.dispose();
      }
      pending.complete(false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      scheduler.dispose();
      expect(calls, 1);
    });
  }

  testWidgets('disposed scheduler ignores reconnect entrypoints', (
    tester,
  ) async {
    var calls = 0;
    final scheduler = ReconnectScheduler(
      logger: Logger(level: Level.off),
      onReconnect: (_, _) async {
        calls++;
        return true;
      },
      getPeerIp: () => '192.168.1.8',
      getPeerPort: () => 45678,
    );
    addTearDown(scheduler.dispose);
    scheduler.dispose();
    scheduler.markDisconnected();
    scheduler.forceReconnect();
    scheduler.scheduleReconnect();
    await tester.pump(const Duration(seconds: 30));
    expect(calls, 0);
    expect(scheduler.isDisconnected, isFalse);
  });

  testWidgets('invalid endpoint retries only once it becomes usable', (
    tester,
  ) async {
    final calls = <(String, int)>[];
    String? ip;
    var port = 0;
    final scheduler = ReconnectScheduler(
      logger: Logger(level: Level.off),
      onReconnect: (ip, port) async {
        calls.add((ip, port));
        return true;
      },
      getPeerIp: () => ip,
      getPeerPort: () => port,
    );
    addTearDown(scheduler.dispose);
    scheduler.scheduleReconnect();
    await tester.pump(const Duration(seconds: 2));
    ip = '192.168.1.8';
    port = 65536;
    await tester.pump(const Duration(seconds: 2));
    expect(calls, isEmpty);
    port = 45678;
    await tester.pump(const Duration(seconds: 2));
    expect(calls, [('192.168.1.8', 45678)]);
    scheduler.dispose();
  });

  testWidgets('timeouts retry with backoff and success ends retries', (
    tester,
  ) async {
    final first = Completer<bool>();
    var calls = 0;
    final scheduler = ReconnectScheduler(
      logger: Logger(level: Level.off),
      onReconnect: (_, _) {
        calls++;
        return calls == 1 ? first.future : Future.value(true);
      },
      getPeerIp: () => '192.168.1.8',
      getPeerPort: () => 45678,
    );
    addTearDown(scheduler.dispose);
    scheduler.scheduleReconnect();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 3));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 2);
    first.complete(false);
    await tester.pump(const Duration(seconds: 30));
    expect(calls, 2);
    scheduler.dispose();
  });
}
