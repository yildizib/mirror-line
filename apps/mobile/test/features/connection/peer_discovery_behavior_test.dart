import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/lan_beacon.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/subnet_scanner.dart';
import 'package:mirrorline/features/sync/base/peer_discovery_coordinator.dart';

void main() {
  test(
    'beacons reject unrelated peers and select reachable addresses',
    () async {
      final h = _Harness();
      addTearDown(h.coordinator.dispose);
      await h.coordinator.startListening();
      await h.coordinator.startListening();
      expect(h.listener.starts, 1);
      expect(h.listener.identity, 'self');
      expect(h.listener.ips, ['192.168.1.2']);

      await h.listener.emit(_beacon(peerId: 'stranger'));
      expect(h.discoveries, isEmpty);
      await h.listener.emit(_beacon(ips: ['10.1.0.9', '192.168.1.8']));
      expect(h.discoveries.last, ('192.168.1.8', 45678, false));
      expect(h.coordinator.beaconIps, ['10.1.0.9', '192.168.1.8']);
      expect(
        () => h.coordinator.beaconIps.add('192.168.1.99'),
        throwsUnsupportedError,
      );
      await h.listener.emit(_beacon(ips: ['10.2.0.5']));
      expect(h.discoveries.last.$1, '10.2.0.5');
      expect(h.coordinator.beaconIps, ['10.2.0.5']);
      await h.listener.emit(_beacon());
      expect(h.discoveries.last.$1, '203.0.113.5');
      expect(h.coordinator.beaconIps, isEmpty);
      h.coordinator.markConnected();
      expect(h.coordinator.beaconIps, isEmpty);
    },
  );

  test('scan grace is first-disconnect based and backoff is bounded', () async {
    final h = _Harness();
    addTearDown(h.coordinator.dispose);
    h.coordinator.markDisconnected();
    h.advance(20);
    h.coordinator.markDisconnected();
    await h.coordinator.maybeRunFallbackScan();
    expect(h.scanner.calls, 0);
    h.advance(5);
    await h.coordinator.maybeRunFallbackScan();
    expect(h.scanner.calls, 1);
    expect(h.discoveries.single, ('192.168.1.8', 45678, true));
    h.advance(59);
    await h.coordinator.maybeRunFallbackScan();
    expect(h.scanner.calls, 1);
    h.advance(1);
    await h.coordinator.maybeRunFallbackScan();
    expect(h.scanner.calls, 2);
    await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
    expect(h.scanner.calls, 3);
  });

  test(
    'in-flight scans are not duplicated and stale results are ignored',
    () async {
      for (final terminal in ['invalidate', 'connected', 'dispose']) {
        final h = _Harness();
        final pending = Completer<String?>();
        h.scanner.pending = pending;
        final first = h.coordinator.maybeRunFallbackScan(
          immediate: true,
          force: true,
        );
        await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
        expect(h.scanner.calls, 1);
        switch (terminal) {
          case 'invalidate':
            h.coordinator.invalidate();
          case 'connected':
            h.coordinator.markConnected();
          case 'dispose':
            h.coordinator.dispose();
        }
        pending.complete('192.168.1.8');
        await first;
        expect(h.discoveries, isEmpty, reason: terminal);
        h.coordinator.dispose();
      }
    },
  );

  test(
    'scan failures release the guard and invalid endpoints never scan',
    () async {
      final h = _Harness();
      addTearDown(h.coordinator.dispose);
      h.port = 65536;
      await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
      expect(h.scanner.calls, 0);
      h.port = 45678;
      h.scanner.failure = StateError('test probe failure');
      await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
      expect(h.discoveries, isEmpty);
      h.scanner.failure = null;
      await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
      expect(h.discoveries, [('192.168.1.8', 45678, true)]);
      h.scanner.result = null;
      await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
      expect(h.discoveries, hasLength(1));
    },
  );

  test('broadcast updates and throttling stop at disposal', () async {
    final h = _Harness();
    await h.coordinator.startListening();
    h.ips = ['10.0.0.3'];
    h.coordinator.updateBeaconInfo();
    expect(h.listener.ips, ['10.0.0.3']);
    h.coordinator.setThrottle(true);
    h.coordinator.setThrottle(false);
    expect(h.listener.throttles, [true, false]);
    h.coordinator.dispose();
    await h.coordinator.startListening();
    await h.coordinator.maybeRunFallbackScan(immediate: true, force: true);
    h.coordinator.updateBeaconInfo();
    h.coordinator.setThrottle(true);
    h.coordinator.markDisconnected();
    await h.listener.emit(_beacon(ips: ['10.0.0.9']));
    expect(h.listener.starts, 1);
    expect(h.listener.stops, 1);
    expect(h.listener.updates, 1);
    expect(h.listener.throttles, [true, false]);
    expect(h.scanner.calls, 0);
    expect(h.discoveries, isEmpty);
    expect(h.coordinator.isDisconnected, isFalse);
  });

  test('listener finishing startup after disposal is stopped', () async {
    final h = _Harness();
    final startup = Completer<void>();
    h.listener.startup = startup;
    final starting = h.coordinator.startListening();
    h.coordinator.dispose();
    startup.complete();
    await starting;
    expect(h.listener.isListening, isFalse);
    expect(h.listener.stops, 2);
  });
}

BeaconInfo _beacon({String peerId = 'trusted', List<String> ips = const []}) =>
    BeaconInfo(
      peerId: peerId,
      tcpPort: 45678,
      deviceName: 'Peer',
      ip: '203.0.113.5',
      ips: ips,
    );

class _Harness {
  final listener = _Listener();
  final scanner = _Scanner();
  final discoveries = <(String, int, bool)>[];
  var now = DateTime.utc(2026, 11, 29);
  var port = 45678;
  var ips = ['192.168.1.2'];
  late final coordinator = PeerDiscoveryCoordinator(
    logger: Logger(level: Level.off),
    listener: listener,
    scanner: scanner,
    clock: () => now,
    onDiscovered: (ip, port, {required fromScan}) async {
      discoveries.add((ip, port, fromScan));
    },
    getPeerId: () => 'self',
    getPeerPort: () => port,
    getDeviceName: () => 'This phone',
    getAllLocalIps: () => ips,
    getExpectedPeerId: () => 'trusted',
  );

  void advance(int seconds) => now = now.add(Duration(seconds: seconds));
}

class _Listener extends BeaconListener {
  void Function(BeaconInfo)? callback;
  int starts = 0, stops = 0, updates = 0;
  bool listening = false;
  String? identity;
  List<String>? ips;
  final throttles = <bool>[];
  Completer<void>? startup;

  @override
  bool get isListening => listening;

  @override
  Future<void> start({
    required void Function(BeaconInfo) onBeacon,
    String? peerId,
    int? tcpPort,
    String? deviceName,
    List<String>? ips,
  }) async {
    starts++;
    callback = onBeacon;
    identity = peerId;
    this.ips = ips;
    if (startup != null) await startup!.future;
    listening = true;
  }

  @override
  void updateBroadcastInfo({
    String? peerId,
    int? tcpPort,
    String? deviceName,
    List<String>? ips,
  }) {
    updates++;
    this.ips = ips;
  }

  @override
  void setThrottle(bool connected) => throttles.add(connected);

  @override
  Future<void> stop() async {
    stops++;
    listening = false;
  }

  Future<void> emit(BeaconInfo info) async => callback!(info);
}

class _Scanner extends SubnetScanner {
  int calls = 0;
  String? result = '192.168.1.8';
  Object? failure;
  Completer<String?>? pending;

  @override
  Future<String?> findHostWithOpenPortMulti({
    required List<String> localIps,
    required int port,
    Duration perHostTimeout = const Duration(milliseconds: 400),
    int concurrency = 24,
    void Function(int batch, int totalBatches, String subnet)? onProgress,
  }) async {
    calls++;
    if (failure != null) throw failure!;
    return pending == null ? result : await pending!.future;
  }
}
