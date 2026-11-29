import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/base/force_connect_strategy.dart';
import 'package:mirrorline/features/sync/ui_service/connection_status_provider.dart';

ForceConnectStrategy _strategy({
  String? storedIp = '10.0.0.2',
  List<String> beaconIps = const [],
  List<String> allLocalIps = const [],
  String? localIp,
  required Future<bool> Function(
    String,
    int,
    ConnectionStatusNotifier, {
    required String label,
    Duration? connectTimeout,
  })
  connect,
  Future<List<String>> Function(ConnectionStatusNotifier, String)? known,
  Future<String?> Function(List<String>, int, ConnectionStatusNotifier)? scan,
  required void Function(String, int) recorded,
}) => ForceConnectStrategy(
  storedIp: storedIp,
  beaconIps: beaconIps,
  allLocalIps: allLocalIps,
  localIp: localIp,
  peerId: 'peer',
  peerPort: 45678,
  connectWithProgress: connect,
  lookupKnownNetworkIp: known ?? (_, _) async => [],
  scanSubnetsWithProgress: scan ?? (_, _, _) async => null,
  recordDiscoveredAddress: recorded,
);

void main() {
  test('fails before discovery when no peer address is configured', () async {
    var connected = false;
    final strategy = _strategy(
      storedIp: null,
      connect: (_, _, _, {required label, connectTimeout}) async {
        fail('connection must not be attempted');
      },
      recorded: (_, _) => fail('address must not be recorded'),
    );

    expect(
      await strategy.execute(
        ConnectionStatusNotifier(),
        () => connected,
        () => false,
      ),
      isFalse,
    );
  });

  test('records first successful candidate and stops later attempts', () async {
    final attempts = <String>[];
    final recorded = <String>[];
    final strategy = _strategy(
      beaconIps: const ['10.0.0.3'],
      connect: (ip, _, _, {required label, connectTimeout}) async {
        attempts.add(ip);
        return ip == '10.0.0.3';
      },
      known: (_, _) async => ['10.0.0.4'],
      recorded: (ip, port) => recorded.add('$ip:$port'),
    );

    expect(
      await strategy.execute(
        ConnectionStatusNotifier(),
        () => false,
        () => false,
      ),
      isTrue,
    );
    expect(attempts, containsAllInOrder(['10.0.0.2', '10.0.0.3']));
    expect(attempts, isNot(contains('10.0.0.4')));
    expect(recorded, ['10.0.0.3:45678']);
  });

  test(
    'scan result is connected without short timeout and persisted',
    () async {
      Duration? observedTimeout;
      var recorded = '';
      final strategy = _strategy(
        storedIp: 'unknown',
        allLocalIps: const ['192.168.1.10'],
        connect: (ip, _, _, {required label, connectTimeout}) async {
          observedTimeout = connectTimeout;
          return ip == '192.168.1.77';
        },
        scan: (_, _, _) async => '192.168.1.77',
        recorded: (ip, port) => recorded = '$ip:$port',
      );

      expect(
        await strategy.execute(
          ConnectionStatusNotifier(),
          () => false,
          () => false,
        ),
        isTrue,
      );
      expect(observedTimeout, isNull);
      expect(recorded, '192.168.1.77:45678');
    },
  );

  test('tries beacon candidates when stored address is unknown', () async {
    final attempts = <String>[];
    final strategy = _strategy(
      storedIp: 'unknown',
      beaconIps: const ['10.0.0.3'],
      connect: (ip, _, _, {required label, connectTimeout}) async {
        attempts.add(ip);
        return false;
      },
      recorded: (_, _) => fail('failed candidates must not be persisted'),
    );

    expect(
      await strategy.execute(
        ConnectionStatusNotifier(),
        () => false,
        () => false,
      ),
      isFalse,
    );
    expect(attempts, ['10.0.0.3']);
  });

  test(
    'returns connected when another attempt completed during discovery',
    () async {
      var connectCalled = false;
      final strategy = _strategy(
        connect: (_, _, _, {required label, connectTimeout}) async {
          connectCalled = true;
          return false;
        },
        recorded: (_, _) => fail('no address should be persisted'),
      );

      expect(
        await strategy.execute(
          ConnectionStatusNotifier(),
          () => true,
          () => false,
        ),
        isTrue,
      );
      expect(connectCalled, isFalse);
    },
  );
}
