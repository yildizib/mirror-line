import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/sync/facade/relay_test_facade.dart';
import 'package:mirrorline/features/sync/ui_service/relay_test_controller.dart';

class FakeRelayTestFacade implements RelayTestFacade {
  bool current = true;
  int enqueued = 0;
  int flushed = 0;
  int queued = 0;
  bool failFlush = false;
  bool blockFlush = false;
  bool failCounts = false;
  bool failPeers = false;
  Completer<void>? pendingPeers;
  Completer<void>? pending;

  @override
  Future<bool> sessionCurrent() async => current;

  @override
  Future<List<RelayTestPeer>> peers() async {
    await pendingPeers?.future;
    if (failPeers) throw StateError('offline');
    return const [
      RelayTestPeer('peer', 'Phone'),
      RelayTestPeer('other', 'Other'),
    ];
  }

  @override
  Future<String> enqueue(String peer, Future<bool> Function() guard) async {
    enqueued++;
    await pending?.future;
    if (!await guard()) throw StateError('consent withdrawn');
    queued++;
    return 'test';
  }

  @override
  Future<int> flush(String peer, Future<bool> Function() guard) async {
    if (blockFlush) throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    if (failFlush) throw StateError('offline');
    if (await guard()) {
      flushed += queued;
      queued = 0;
    }
    return flushed;
  }

  @override
  Future<RelayTestCounts> counts(String peer) async {
    if (failCounts) throw StateError('offline');
    return (queued: queued, accepted: flushed, received: 0, uncertain: 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('requires local consent, and peer changes revoke it', () async {
    final facade = FakeRelayTestFacade();
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    await controller.sendTest();
    expect(facade.enqueued, 0);
    controller.setConsent(true);
    await controller.sendTest();
    expect(facade.flushed, 1);
    await controller.selectPeer('other');
    expect(controller.consent, false);
    expect(controller.countsAvailable, true);
    controller.dispose();
  });

  test(
    'withdrawal fences in-flight work and suppresses stale results',
    () async {
      final facade = FakeRelayTestFacade()..pending = Completer<void>();
      final controller = RelayTestController(facade);
      await controller.refresh();
      await controller.selectPeer('peer');
      controller.setConsent(true);
      final send = controller.sendTest();
      await Future<void>.delayed(Duration.zero);
      controller.setConsent(false);
      expect(controller.countsAvailable, false);
      controller.setConsent(true);
      await controller.sendTest();
      expect(facade.enqueued, 1);
      controller.setConsent(false);
      facade.pending!.complete();
      await send;
      expect(facade.flushed, 0);
      expect(controller.error, isNull);
      expect(controller.status, isNull);
      await controller.refreshCounts();
      expect(controller.countsAvailable, true);
      expect(controller.consent, false);
      controller.dispose();
    },
  );

  test('session loss disables consent without sending', () async {
    final facade = FakeRelayTestFacade();
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    controller.setConsent(true);
    facade.current = false;
    await controller.sendTest();
    expect(controller.consent, false);
    expect(facade.enqueued, 0);
    controller.dispose();
  });

  test('failed send reports durable queue; retry does not enqueue', () async {
    final facade = FakeRelayTestFacade()..failFlush = true;
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    controller.setConsent(true);
    await controller.sendTest();
    expect(controller.error, RelayTestError.unavailable);
    expect(controller.counts.queued, 1);
    facade.failFlush = false;
    await controller.retry();
    expect(facade.enqueued, 1);
    expect(controller.counts.queued, 0);
    expect(controller.counts.accepted, 1);
    controller.dispose();
  });

  test(
    'failed counts are marked unavailable and restart reads saved counts',
    () async {
      final facade = FakeRelayTestFacade()..queued = 2;
      final first = RelayTestController(facade);
      await first.refresh();
      await first.selectPeer('peer');
      expect(first.counts.queued, 2);
      first.dispose();
      final second = RelayTestController(facade);
      await second.refresh();
      facade.failCounts = true;
      await second.selectPeer('peer');
      expect(second.countsAvailable, false);
      expect(second.error, RelayTestError.countsUnavailable);
      facade.failCounts = false;
      await second.retry(); // no consent; does not flush
      expect(facade.flushed, 0);
      second.dispose();
    },
  );

  test('refresh failure removes stale choices and consent', () async {
    final facade = FakeRelayTestFacade();
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    controller.setConsent(true);
    facade.failPeers = true;
    await controller.refresh();
    expect(controller.peers, isEmpty);
    expect(controller.selectedPeerId, isNull);
    expect(controller.consent, false);
    expect(controller.error, RelayTestError.unavailable);
    controller.dispose();
  });

  test(
    'refresh reads local counts for selected peer without consent',
    () async {
      final facade = FakeRelayTestFacade();
      final controller = RelayTestController(facade);
      await controller.refresh();
      await controller.selectPeer('peer');
      facade.queued = 3;
      await controller.refresh();
      expect(controller.counts.queued, 3);
      expect(controller.consent, false);
      controller.dispose();
    },
  );

  test('key recovery failure is not presented as a successful retry', () async {
    final facade = FakeRelayTestFacade()..blockFlush = true;
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    controller.setConsent(true);
    await controller.sendTest();
    expect(controller.error, RelayTestError.keyOrPeerBlocked);
    expect(controller.status, isNull);
    expect(controller.counts.queued, 1);
    expect(facade.enqueued, 1);
    controller.dispose();
  });

  test('session change during refresh clears old results', () async {
    final facade = FakeRelayTestFacade();
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    facade.pendingPeers = Completer<void>();
    final refresh = controller.refresh();
    await Future<void>.delayed(Duration.zero);
    facade.current = false;
    facade.pendingPeers!.complete();
    await refresh;
    expect(controller.peers, isEmpty);
    expect(controller.selectedPeerId, isNull);
    expect(controller.countsAvailable, false);
    expect(controller.error, RelayTestError.sessionExpired);
    controller.dispose();
  });

  test('dispose during send fences completion', () async {
    final facade = FakeRelayTestFacade()..pending = Completer<void>();
    final controller = RelayTestController(facade);
    await controller.refresh();
    await controller.selectPeer('peer');
    controller.setConsent(true);
    final send = controller.sendTest();
    await Future<void>.delayed(Duration.zero);
    controller.dispose();
    facade.pending!.complete();
    await send;
    expect(facade.flushed, 0);
  });
}
