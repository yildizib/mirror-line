import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_test_facade.dart';

class Tokens implements AccountTokenStore {
  AccountTokenSet? value;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class Account implements AccountSessionFacade {
  Account(this.tokenStore);
  @override
  final Tokens tokenStore;
  List<AccountDevice> devices = [];
  @override
  Future<AccountResult<List<AccountDevice>>> listDevices() async =>
      AccountSuccess(devices);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Keys implements KeyLifecycleFacade {
  @override
  String get userId => 'user';
  @override
  String get deviceId => 'self';
  String? errorCode;
  @override
  Future<DevicePublicKeyVersion> trustedPeerKey(
    String peerDeviceId, {
    int? verificationVersion,
  }) async {
    if (errorCode != null) throw KeyLifecycleException(errorCode!);
    if (peerDeviceId == 'untrusted') {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    return const DevicePublicKeyVersion(
      keyVersion: 1,
      status: DeviceKeyStatus.active,
      signingPublicKey: '',
      encryptionPublicKey: '',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Relay implements EncryptedRelayFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AccountTokenSet session(String token) => AccountTokenSet(
  userId: 'user',
  deviceId: 'self',
  accessToken: token,
  refreshToken: 'refresh-$token',
);

AccountDevice device(String id, String name, {String status = 'ACTIVE'}) =>
    AccountDevice(
      deviceId: id,
      role: 'SOURCE',
      status: status,
      displayName: name,
      createdAt: DateTime.utc(2024),
    );

void main() {
  test('new login on same device invalidates the old exact session', () async {
    final tokens = Tokens()..value = session('old');
    final facade = (await RelayTestFacade.create(
      Account(tokens),
      Keys(),
      Relay(),
    ))!;
    expect(await facade.sessionCurrent(), true);
    await tokens.clear();
    await tokens.write(session('new'));
    expect(await facade.sessionCurrent(), false);
  });

  test(
    'peer names are safe and only verified active peers are listed',
    () async {
      final tokens = Tokens()..value = session('old');
      final account = Account(tokens)
        ..devices = [
          device('self', 'Self'),
          device('untrusted', 'Untrusted'),
          device('inactive', 'Inactive', status: 'REVOKED'),
          device('id', 'id'),
          device('bad', 'bad\u202ename'),
          device('long', '${'a' * 59}😀x'),
        ];
      final keys = Keys();
      final facade = (await RelayTestFacade.create(account, keys, Relay()))!;
      final peers = await facade.peers();
      expect(peers.map((p) => p.deviceId), ['id', 'bad', 'long']);
      expect(peers[0].name, 'Device');
      expect(peers[1].name, 'Device');
      expect(peers[2].name, '${'a' * 59}😀');
      keys.errorCode = 'NETWORK_UNAVAILABLE';
      await expectLater(facade.peers(), throwsA(isA<KeyLifecycleException>()));
    },
  );
}
