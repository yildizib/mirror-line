import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/secure_account_token_store.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/pairing/base/compared_peer_store.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_gateway.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/source_enrollment_pairing_composition_provider.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';

void main() {
  testWidgets('retry invalidates failed composition and rebuilds presenter', (
    tester,
  ) async {
    const userId = '00000000-0000-4000-8000-000000000010';
    const deviceId = '00000000-0000-4000-8000-000000000011';
    const tokens = AccountTokenSet(
      accessToken: 'access',
      refreshToken: 'refresh',
      userId: userId,
      deviceId: deviceId,
    );
    final vault = DeviceKeyVault(
      userId: userId,
      deviceId: deviceId,
      storage: _Storage(),
    );
    await vault.write({'activeKeyVersion': 1, 'keys': []});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourcePairingTokenStoreProvider.overrideWithValue(
            _TokenStore(tokens),
          ),
          sourcePairingTransportProvider.overrideWithValue(_Transport()),
          sourcePairingVaultProvider.overrideWith((_, _) => vault),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              final state = ref.watch(mainPairingPresenterProvider);
              return TextButton(
                onPressed: () => retryPairingPresenter(ref, isMain: true),
                child: Text(
                  state.hasError
                      ? 'error'
                      : state.hasValue
                      ? 'ready'
                      : 'loading',
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('error'), findsOneWidget);
    final key = await DeviceKeyVault.keyRecord(
      1,
      await Ed25519().newKeyPairFromSeed(List.filled(32, 3)),
      await X25519().newKeyPairFromSeed(List.filled(32, 4)),
      DeviceKeyStatus.active,
    );
    await vault.write({
      'activeKeyVersion': 1,
      'keys': [key],
    });
    await tester.tap(find.text('error'));
    await tester.pumpAndSettle();
    expect(find.text('ready'), findsOneWidget);
  });
  for (final invalid in ['seed', 'agreement', 'duplicate', 'recovery']) {
    test('composition rejects invalid active key: $invalid', () async {
      const userId = '00000000-0000-4000-8000-000000000010';
      const deviceId = '00000000-0000-4000-8000-000000000011';
      const tokens = AccountTokenSet(
        accessToken: 'access',
        refreshToken: 'refresh',
        userId: userId,
        deviceId: deviceId,
      );
      final storage = _Storage();
      final vault = DeviceKeyVault(
        userId: userId,
        deviceId: deviceId,
        storage: storage,
      );
      final key = await DeviceKeyVault.keyRecord(
        1,
        await Ed25519().newKeyPairFromSeed(List<int>.filled(32, 3)),
        await X25519().newKeyPairFromSeed(List<int>.filled(32, 4)),
        DeviceKeyStatus.active,
      );
      if (invalid == 'seed') {
        key['signingSeed'] = KeyRotationCrypto.encode(List<int>.filled(32, 5));
      }
      if (invalid == 'agreement') {
        key['encryptionSeed'] = KeyRotationCrypto.encode(
          List<int>.filled(32, 5),
        );
      }
      await vault.write({
        'activeKeyVersion': 1,
        'recoveryRequired': invalid == 'recovery',
        'keys': [
          key,
          if (invalid == 'duplicate') Map<String, Object?>.from(key),
        ],
      });
      final transport = _Transport();
      final container = ProviderContainer(
        overrides: [
          sourcePairingTokenStoreProvider.overrideWithValue(
            _TokenStore(tokens),
          ),
          sourcePairingTransportProvider.overrideWithValue(transport),
          sourcePairingVaultProvider.overrideWith((_, _) => vault),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(sourceEnrollmentPairingFacadeProvider.future),
        throwsStateError,
      );
      expect(transport.requests, isEmpty);
    });
  }
  test(
    'only locally confirmed pairing evidence survives completion and restart',
    () async {
      const userId = '00000000-0000-4000-8000-000000000010';
      const deviceId = '00000000-0000-4000-8000-000000000011';
      const peerId = '00000000-0000-4000-8000-000000000013';
      const pairingId = '00000000-0000-4000-8000-000000000012';
      final storage = _Storage();
      final vault = DeviceKeyVault(
        userId: userId,
        deviceId: deviceId,
        storage: storage,
      );
      await vault.write({'peerPins': <String, Object?>{}});
      ComparedPeerStore store() =>
          ComparedPeerStore(vault: vault, userId: userId, deviceId: deviceId);
      final fingerprint = KeyRotationCrypto.encode(List<int>.filled(32, 1));
      ServerPairingTransaction transaction(
        ServerPairingState state, {
        int version = 1,
      }) => ServerPairingTransaction(
        pairingId: pairingId,
        state: state,
        localRole: ServerPairingRole.source,
        expiresAt: DateTime.utc(2030),
        capacity: const PairingCapacity(current: 1, maximum: 5),
        transcript: PairingProofTranscript(
          pairingId: pairingId,
          challenge: fingerprint,
          protocolVersion: 1,
          main: PairingCanonicalIdentity(
            userId: userId,
            deviceId: peerId,
            role: ServerPairingRole.main,
            keyVersion: version,
            keyFingerprint: fingerprint,
          ),
          source: PairingCanonicalIdentity(
            userId: userId,
            deviceId: deviceId,
            role: ServerPairingRole.source,
            keyVersion: 1,
            keyFingerprint: fingerprint,
          ),
        ),
      );
      await store().observe(transaction(ServerPairingState.completed));
      expect((await vault.read())!['comparedPeers'], isNull);
      await store().confirm(transaction(ServerPairingState.proofsVerified));
      expect(await store().pendingPairings(), {
        pairingId: ServerPairingRole.source,
      });
      await expectLater(
        store().observe(transaction(ServerPairingState.completed, version: 2)),
        throwsA(isA<ServerPairingApiException>()),
      );
      await expectLater(
        store().confirm(
          transaction(ServerPairingState.proofsVerified, version: 2),
        ),
        throwsA(isA<ServerPairingApiException>()),
      );
      await store().observe(transaction(ServerPairingState.completed));
      expect(await store().pendingPairings(), isEmpty);
      final peers = (await vault.read())!['comparedPeers'] as Map;
      expect(peers[peerId], containsPair('keyFingerprint', fingerprint));
      await store().confirm(transaction(ServerPairingState.proofsVerified));
      await store().discard(pairingId);
      await store().observe(
        transaction(ServerPairingState.completed, version: 2),
      );
      expect((await vault.read())!['comparedPeers'], peers);
    },
  );

  test(
    'pairing composition signs with the active enrolled key after rotation',
    () async {
      final storage = _Storage();
      const userId = '00000000-0000-4000-8000-000000000010';
      const deviceId = '00000000-0000-4000-8000-000000000011';
      final stale = await Ed25519().newKeyPairFromSeed(List<int>.filled(32, 3));
      final active = await Ed25519().newKeyPairFromSeed(
        List<int>.filled(32, 7),
      );
      final agreement = await X25519().newKeyPairFromSeed(
        List<int>.filled(32, 8),
      );
      final vault = DeviceKeyVault(
        userId: userId,
        deviceId: deviceId,
        storage: storage,
      );
      await vault.write({
        'activeKeyVersion': 2,
        'recoveryRequired': false,
        'keys': [
          await DeviceKeyVault.keyRecord(
            1,
            stale,
            await X25519().newKeyPairFromSeed(List<int>.filled(32, 4)),
            DeviceKeyStatus.retiring,
          ),
          await DeviceKeyVault.keyRecord(
            2,
            active,
            agreement,
            DeviceKeyStatus.active,
          ),
        ],
        'pendingRequest': null,
        'peerPins': <String, Object?>{},
      });
      final activePublic = KeyRotationCrypto.encode(
        (await active.extractPublicKey()).bytes,
      );
      final activeFingerprint = ProtocolCrypto.pairingKeyFingerprint(
        KeyRotationCrypto.decode(activePublic, 32),
        (await agreement.extractPublicKey()).bytes,
      );
      final transcript = PairingProofTranscript(
        pairingId: '00000000-0000-4000-8000-000000000012',
        challenge: KeyRotationCrypto.encode(List<int>.filled(32, 9)),
        protocolVersion: 1,
        main: PairingCanonicalIdentity(
          userId: userId,
          deviceId: '00000000-0000-4000-8000-000000000013',
          role: ServerPairingRole.main,
          keyVersion: 1,
          keyFingerprint: KeyRotationCrypto.encode(List<int>.filled(32, 1)),
        ),
        source: PairingCanonicalIdentity(
          userId: userId,
          deviceId: deviceId,
          role: ServerPairingRole.source,
          keyVersion: 2,
          keyFingerprint: activeFingerprint,
        ),
      );
      final transport = _Transport();
      const tokens = AccountTokenSet(
        accessToken: 'access',
        refreshToken: 'refresh',
        userId: userId,
        deviceId: deviceId,
      );
      final container = ProviderContainer(
        overrides: [
          sourcePairingTokenStoreProvider.overrideWithValue(
            _TokenStore(tokens),
          ),
          sourcePairingTransportProvider.overrideWithValue(transport),
          sourcePairingVaultProvider.overrideWith(
            (_, _) => DeviceKeyVault(
              userId: userId,
              deviceId: deviceId,
              storage: storage,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final facade = await container.read(
        sourceEnrollmentPairingFacadeProvider.future,
      );

      await facade!.submitProof(
        ServerPairingTransaction(
          pairingId: transcript.pairingId,
          state: ServerPairingState.redeemed,
          localRole: ServerPairingRole.source,
          expiresAt: DateTime.now().add(const Duration(minutes: 5)),
          capacity: const PairingCapacity(current: 1, maximum: 5),
          transcript: transcript,
        ),
      );

      final request = transport.requests.single;
      expect(request.path, '/v1/pairings/${transcript.pairingId}/proofs');
      final signature = request.body!['signature']! as String;
      expect(
        await Ed25519().verify(
          ProtocolCrypto.pairingTranscriptBytes(transcript.canonicalFields()),
          signature: Signature(
            KeyRotationCrypto.decode(signature, 64),
            publicKey: SimplePublicKey(
              KeyRotationCrypto.decode(activePublic, 32),
              type: KeyPairType.ed25519,
            ),
          ),
        ),
        isTrue,
      );

      transport.requests.clear();
      await facade.submitProof(
        ServerPairingTransaction(
          pairingId: transcript.pairingId,
          state: ServerPairingState.redeemed,
          localRole: ServerPairingRole.source,
          expiresAt: DateTime.now().add(const Duration(minutes: 5)),
          capacity: const PairingCapacity(current: 1, maximum: 5),
          transcript: PairingProofTranscript(
            pairingId: transcript.pairingId,
            challenge: transcript.challenge,
            protocolVersion: transcript.protocolVersion,
            main: transcript.main,
            source: PairingCanonicalIdentity(
              userId: userId,
              deviceId: deviceId,
              role: ServerPairingRole.source,
              keyVersion: 1,
              keyFingerprint: activeFingerprint,
            ),
          ),
        ),
      );
      expect(transport.requests, isEmpty);
    },
  );
}

class _Storage implements AccountSecureKeyValueStore {
  final values = <String, String>{};
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _TokenStore implements AccountTokenStore {
  _TokenStore(this.value);
  final AccountTokenSet value;
  @override
  Future<void> clear() async {}
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async {}
}

class _Transport implements AccountHttpTransport {
  final requests = <AccountHttpRequest>[];
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    return const AccountHttpResponse(statusCode: 400, body: {});
  }
}
