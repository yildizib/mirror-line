import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/facade/legacy_pairing_dispatch.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/socket_manager.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/pairing_socket.dart';

void main() {
  test('forwards the request and waits for its handler', () async {
    final completion = Completer<void>();
    Map<String, dynamic>? received;
    String? address;
    final dispatch = LegacyPairingDispatch(
      onRequest: (payload, {liveRemoteAddress}) {
        received = payload;
        address = liveRemoteAddress;
        return completion.future;
      },
      onAck: (_) {},
      onDisconnected: (_) {},
    );
    final payload = <String, dynamic>{'deviceId': 'peer'};
    var finished = false;
    final pending = dispatch
        .request(payload, liveRemoteAddress: '192.0.2.1')
        .then((_) => finished = true);
    await Future<void>.delayed(Duration.zero);
    expect(identical(received, payload), isTrue);
    expect(address, '192.0.2.1');
    expect(finished, isFalse);
    completion.complete();
    await pending;
    expect(finished, isTrue);
  });

  test('propagates request failure with a nullable remote address', () async {
    final failure = StateError('request failed');
    String? receivedAddress = 'unset';
    final dispatch = LegacyPairingDispatch(
      onRequest: (_, {liveRemoteAddress}) async {
        receivedAddress = liveRemoteAddress;
        throw failure;
      },
      onAck: (_) {},
      onDisconnected: (_) {},
    );
    await expectLater(dispatch.request({}), throwsA(same(failure)));
    expect(receivedAddress, isNull);
  });

  test('forwards ACK payload and the exact disconnected socket', () {
    Map<String, dynamic>? received;
    PairingSocket? disconnected;
    final dispatch = LegacyPairingDispatch(
      onRequest: (_, {liveRemoteAddress}) async {},
      onAck: (payload) => received = payload,
      onDisconnected: (socket) => disconnected = socket,
    );
    final payload = <String, dynamic>{'pairingId': 'pair'};
    final socket = SocketManager(
      onMessage: (_) {},
      onConnected: () {},
      onDisconnected: () {},
    );
    dispatch.acknowledge(payload);
    dispatch.disconnected(socket);
    expect(identical(received, payload), isTrue);
    expect(identical(disconnected, socket), isTrue);
  });
}
