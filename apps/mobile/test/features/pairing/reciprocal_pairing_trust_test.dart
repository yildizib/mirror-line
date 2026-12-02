import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/source_enrollment_pairing_composition_provider.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';

const _user = '00000000-0000-4000-8000-000000000010';
const _main = '00000000-0000-4000-8000-000000000011';
const _source = '00000000-0000-4000-8000-000000000012';
const _pair = '00000000-0000-4000-8000-000000000013';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'both role compositions persist only mutually confirmed trust',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final vaults = {
        for (final id in [_main, _source])
          id: DeviceKeyVault(userId: _user, deviceId: id),
      };
      for (final entry in vaults.entries) {
        final seed = entry.key == _main ? 3 : 7;
        await entry.value.installRegisteredKeys(
          signing: await Ed25519().newKeyPairFromSeed(List.filled(32, seed)),
          encryption: await X25519().newKeyPairFromSeed(
            List.filled(32, seed + 1),
          ),
          activatedAt: DateTime.utc(2026),
        );
      }
      final server = await _Server.create(vaults);
      ProviderContainer container(String id) {
        final tokens = _Tokens(id);
        return ProviderContainer(
          overrides: [
            accountSessionFacadeProvider.overrideWithValue(
              AccountSessionFacade(
                gateway: HttpAccountApiGateway(server),
                tokenStore: tokens,
              ),
            ),
            sourcePairingTokenStoreProvider.overrideWithValue(tokens),
            sourcePairingTransportProvider.overrideWithValue(server),
            keyLifecycleTokenStoreProvider.overrideWithValue(tokens),
            keyLifecycleTransportProvider.overrideWithValue(server),
          ],
        );
      }

      var main = container(_main);
      var source = container(_source);
      addTearDown(() {
        main.dispose();
        source.dispose();
      });
      main.listen(mainPairingPresenterProvider, (_, _) {});
      source.listen(sourceEnrollmentPairingPresenterProvider, (_, _) {});
      main.listen(keyLifecycleFacadeProvider, (_, _) {});
      source.listen(keyLifecycleFacadeProvider, (_, _) {});
      final mainPresenter = (await main.read(
        mainPairingPresenterProvider.future,
      ))!;
      final sourcePresenter = (await source.read(
        sourceEnrollmentPairingPresenterProvider.future,
      ))!;
      final mainKeys = (await main.read(keyLifecycleFacadeProvider.future))!;
      final sourceKeys = (await source.read(
        keyLifecycleFacadeProvider.future,
      ))!;

      for (final check in [
        mainKeys.trustedPeerKey(_source),
        sourceKeys.trustedPeerKey(_main),
      ]) {
        await expectLater(check, throwsA(isA<KeyLifecycleException>()));
      }
      await mainPresenter.loadEligibility();
      mainPresenter.showIntroduction();
      await mainPresenter.create();
      await sourcePresenter.redeemManual(mainPresenter.transferCode!);
      await mainPresenter.refresh();
      await sourcePresenter.refresh();
      expect(mainPresenter.destination, PairingDestination.comparison);
      expect(sourcePresenter.destination, PairingDestination.comparison);
      expect(mainPresenter.comparison, sourcePresenter.comparison);

      mainPresenter.match();
      expect(mainPresenter.destination, PairingDestination.review);
      await mainPresenter.confirmReview();
      expect(
        mainPresenter.state.transaction!.state,
        ServerPairingState.comparisonConfirmed,
      );
      await sourcePresenter.refresh();
      expect(
        sourcePresenter.state.transaction!.state,
        ServerPairingState.comparisonConfirmed,
      );
      expect(sourcePresenter.destination, PairingDestination.comparison);
      await expectLater(
        sourceKeys.trustedPeerKey(_main),
        throwsA(isA<KeyLifecycleException>()),
      );
      await sourcePresenter.confirmReview();
      expect(sourcePresenter.destination, PairingDestination.completed);
      await mainPresenter.refresh();
      expect(mainPresenter.destination, PairingDestination.completed);
      expect(server.confirmations, [_main, _source]);

      main.dispose();
      source.dispose();
      main = container(_main);
      source = container(_source);
      main.listen(keyLifecycleFacadeProvider, (_, _) {});
      source.listen(keyLifecycleFacadeProvider, (_, _) {});
      final restartedMain = (await main.read(
        keyLifecycleFacadeProvider.future,
      ))!;
      final restartedSource = (await source.read(
        keyLifecycleFacadeProvider.future,
      ))!;
      final sourceKey = await restartedMain.trustedPeerKey(_source);
      final mainKey = await restartedSource.trustedPeerKey(_main);
      expect(
        sourceKey.signingPublicKey,
        server.publicKeys[_source]!['signingPublicKey'],
      );
      expect(
        mainKey.signingPublicKey,
        server.publicKeys[_main]!['signingPublicKey'],
      );
      expect(
        sourceKey.encryptionPublicKey,
        server.publicKeys[_source]!['encryptionPublicKey'],
      );
      expect(
        mainKey.encryptionPublicKey,
        server.publicKeys[_main]!['encryptionPublicKey'],
      );
    },
  );
}

class _Tokens implements AccountTokenStore {
  _Tokens(String deviceId)
    : value = AccountTokenSet(
        accessToken: deviceId,
        refreshToken: 'refresh',
        userId: _user,
        deviceId: deviceId,
      );
  final AccountTokenSet value;
  @override
  Future<void> clear() async {}
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async {}
}

class _Server implements AccountHttpTransport {
  _Server(this.publicKeys, this.transcript);
  final Map<String, Map<String, Object?>> publicKeys;
  final PairingProofTranscript transcript;
  final proofs = <String>{};
  final confirmations = <String>[];
  String state = 'created';

  static Future<_Server> create(Map<String, DeviceKeyVault> vaults) async {
    final keys = <String, Map<String, Object?>>{};
    for (final entry in vaults.entries) {
      final record = (await entry.value.read())!;
      keys[entry.key] = DevicePublicKeyVersion.fromJson(
        Map<String, Object?>.from((record['keys'] as List).single as Map),
      ).toJson();
    }
    PairingCanonicalIdentity identity(String id, ServerPairingRole role) {
      final key = keys[id]!;
      return PairingCanonicalIdentity(
        userId: _user,
        deviceId: id,
        role: role,
        keyVersion: 1,
        keyFingerprint: ProtocolCrypto.pairingKeyFingerprint(
          KeyRotationCrypto.decode(key['signingPublicKey']! as String, 32),
          KeyRotationCrypto.decode(key['encryptionPublicKey']! as String, 32),
        ),
      );
    }

    return _Server(
      keys,
      PairingProofTranscript(
        pairingId: _pair,
        challenge: KeyRotationCrypto.encode(List.filled(32, 9)),
        main: identity(_main, ServerPairingRole.main),
        source: identity(_source, ServerPairingRole.source),
        protocolVersion: 1,
      ),
    );
  }

  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    final auth =
        request.headers['Authorization'] ?? request.headers['authorization'];
    final id = auth?.replaceFirst('Bearer ', '');
    if (id != _main && id != _source) throw StateError('invalid bearer');
    if (request.path.startsWith('/v1/keys/peers/')) {
      final peer = request.path.split('/').last;
      if (peer == id || !publicKeys.containsKey(peer)) {
        throw StateError('invalid peer');
      }
      return AccountHttpResponse(
        statusCode: 200,
        body: {
          'userId': _user,
          'deviceId': peer,
          'activeKeyVersion': 1,
          'recoveryRequired': false,
          'keys': [publicKeys[peer]],
          'rotations': [],
        },
      );
    }
    if (request.method == 'GET' &&
        request.path == '/v1/pairings/eligibility' &&
        id == _main) {
      return const AccountHttpResponse(
        statusCode: 200,
        body: {
          'capacity': {'current': 0, 'max': 5},
          'eligible': true,
        },
      );
    }
    if (request.method == 'GET' && request.path == '/v1/devices') {
      return const AccountHttpResponse(statusCode: 200, body: []);
    }
    if (request.path == '/v1/pairings' && id == _main) {
      return AccountHttpResponse(
        statusCode: 200,
        body: response(id!, includeCode: true),
      );
    }
    if (request.path == '/v1/pairings/redeem' && id == _source) {
      if (request.body?['code'] != 'ABCDEFGHJK') throw StateError('bad code');
      state = 'redeemed';
    } else if (request.path == '/v1/pairings/$_pair/proofs') {
      final valid = await Ed25519().verify(
        ProtocolCrypto.pairingTranscriptBytes(transcript.canonicalFields()),
        signature: Signature(
          KeyRotationCrypto.decode(request.body!['signature']! as String, 64),
          publicKey: SimplePublicKey(
            KeyRotationCrypto.decode(
              publicKeys[id]!['signingPublicKey']! as String,
              32,
            ),
            type: KeyPairType.ed25519,
          ),
        ),
      );
      if (!valid) throw StateError('invalid proof');
      proofs.add(id!);
      if (proofs.length == 2) state = 'proofs_verified';
    } else if (request.path == '/v1/pairings/$_pair/comparison-confirmations') {
      if (proofs.length != 2 ||
          request.body?['matches'] != true ||
          confirmations.contains(id)) {
        throw StateError('invalid confirmation');
      }
      confirmations.add(id!);
      state = confirmations.length == 2 ? 'completed' : 'comparison_confirmed';
    } else if (request.path != '/v1/pairings/$_pair') {
      throw StateError('unexpected request ${request.path}');
    }
    return AccountHttpResponse(statusCode: 200, body: response(id!));
  }

  Map<String, Object?> response(String id, {bool includeCode = false}) => {
    'pairingId': _pair,
    'localRole': id == _main ? 'MAIN' : 'SOURCE',
    'state': state,
    'protocolVersion': 1,
    'expiresAt': '2099-01-01T00:00:00Z',
    'capacity': {'current': 1, 'max': 5},
    'transcript': state == 'created' ? null : transcript.canonicalFields(),
    'comparisonValue':
        {'proofs_verified', 'comparison_confirmed', 'completed'}.contains(state)
        ? ProtocolCrypto.pairingComparisonValue(transcript.canonicalFields())
        : null,
    if (includeCode) 'code': 'ABCDEFGHJK',
  };
}
