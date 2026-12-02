import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/facade/pairing_facade.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/socket_manager.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/pairing_socket.dart';

class _Pairing extends PairingFacade {
  _Pairing(super.ref, SocketManager? Function() socket)
    : super(currentPairingSocket: socket);
  PairingSocket? received;
  String? ip;
  Map<String, dynamic>? scanner;
  bool fail = false;
  @override
  Future<void> acceptRequest({
    required PairingSocket socketManager,
    required Map<String, dynamic> scannerInfo,
    required String myIp,
  }) async {
    received = socketManager;
    scanner = scannerInfo;
    ip = myIp;
    if (fail) throw StateError('accept failed');
  }
}

void main() {
  test('facade obtains current socket and preserves accept outcome', () async {
    SocketManager? current;
    final provider = Provider<_Pairing>((ref) => _Pairing(ref, () => current));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final pairing = container.read(provider);
    addTearDown(pairing.dispose);
    expect(await pairing.acceptCurrentRequest(myIp: 'local'), isFalse);
    expect(pairing.received, isNull);
    final socket = SocketManager(onMessage: (_) {});
    current = socket;
    expect(await pairing.acceptCurrentRequest(myIp: 'local'), isTrue);
    expect(pairing.received, same(socket));
    expect(pairing.scanner, isEmpty);
    expect(pairing.ip, 'local');
    pairing.fail = true;
    await expectLater(
      pairing.acceptCurrentRequest(myIp: 'local'),
      throwsStateError,
    );
  });
}
