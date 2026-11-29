import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/base/io_account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/pairing/base/compared_peer_store.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_gateway.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_proof_signer.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_transport.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';

final sourcePairingTokenStoreProvider = Provider<AccountTokenStore>(
  (ref) => ref.read(accountSessionFacadeProvider).tokenStore,
);

final sourcePairingSessionClearerProvider =
    Provider<Future<void> Function(AccountTokenSet)>(
      (ref) =>
          (tokens) => ref
              .read(accountSessionFacadeProvider)
              .clearLocalSessionIfCurrent(tokens),
    );

final sourcePairingTransportProvider =
    Provider.autoDispose<AccountHttpTransport>((ref) {
      final transport = IoAccountHttpTransport();
      ref.onDispose(transport.close);
      return transport;
    });

final sourcePairingVaultProvider =
    Provider.family<DeviceKeyVault, AccountTokenSet>(
      (_, tokens) =>
          DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId),
    );

/// Facade-owned composition for a Source enrollment's authenticated pairing.
///
/// It selects exactly the active enrolled key and validates that its seed still
/// derives the registered public key before exposing the pairing facade.
final sourceEnrollmentPairingFacadeProvider =
    FutureProvider.autoDispose<ServerPairingFacade?>((ref) async {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      final store = ref.watch(sourcePairingTokenStoreProvider);
      final tokens = await store.read();
      if (disposed || tokens == null) return null;

      final vault = ref.watch(sourcePairingVaultProvider(tokens));
      final record = await vault.read();
      if (disposed || record == null) return null;
      final signing = await _activeSigningKey(record);
      if (disposed) return null;

      final transport = ref.watch(sourcePairingTransportProvider);
      final facade = ServerPairingFacade(
        gateway: HttpServerPairingGateway(
          _AccountServerPairingTransport(transport),
        ),
        tokenStore: store,
        clearSessionIfCurrent: ref.read(sourcePairingSessionClearerProvider),
        signer: _ActiveEnrollmentProofSigner(signing),
        comparedPeers: ComparedPeerStore(
          vault: vault,
          userId: tokens.userId,
          deviceId: tokens.deviceId,
        ),
      );
      final recovery = await facade.recoverComparedPeers();
      if (recovery is ServerPairingFailureResult<void>) {
        throw StateError(
          'Pairing recovery failed: ${recovery.failure.code.name}',
        );
      }
      return disposed ? null : facade;
    });

Future<_ActiveSigningKey> _activeSigningKey(Map<String, Object?> record) async {
  final activeVersion = record['activeKeyVersion'];
  final keys = record['keys'];
  if (activeVersion is! int || activeVersion < 1 || keys is! List) {
    throw StateError('Invalid enrolled key record.');
  }
  final activeKeys = keys
      .whereType<Map>()
      .map((key) => Map<String, Object?>.from(key))
      .where(
        (key) =>
            key['keyVersion'] == activeVersion && key['status'] == 'ACTIVE',
      )
      .cast<Map<String, Object?>>()
      .toList();
  if (activeKeys.length != 1) {
    throw StateError('Active enrolled key is ambiguous or unavailable.');
  }
  final active = activeKeys.single;
  final seed = active['signingSeed'];
  final publicKey = active['signingPublicKey'];
  final encryptionSeed = active['encryptionSeed'];
  final encryptionPublicKey = active['encryptionPublicKey'];
  if (seed is! String ||
      publicKey is! String ||
      encryptionSeed is! String ||
      encryptionPublicKey is! String ||
      record['recoveryRequired'] == true) {
    throw StateError('Active enrolled keys are unavailable.');
  }
  final keyPair = await Ed25519().newKeyPairFromSeed(
    KeyRotationCrypto.decode(seed, 32),
  );
  if (KeyRotationCrypto.encode((await keyPair.extractPublicKey()).bytes) !=
      publicKey) {
    throw StateError(
      'Active enrolled signing key does not match registration.',
    );
  }
  final agreement = await X25519().newKeyPairFromSeed(
    KeyRotationCrypto.decode(encryptionSeed, 32),
  );
  final agreementPublic = await agreement.extractPublicKey();
  if (KeyRotationCrypto.encode(agreementPublic.bytes) != encryptionPublicKey) {
    throw StateError(
      'Active enrolled agreement key does not match registration.',
    );
  }
  return _ActiveSigningKey(
    version: activeVersion,
    keyPair: keyPair,
    encryptionPublicKey: agreementPublic,
  );
}

class _ActiveSigningKey {
  const _ActiveSigningKey({
    required this.version,
    required this.keyPair,
    required this.encryptionPublicKey,
  });

  final int version;
  final SimpleKeyPair keyPair;
  final SimplePublicKey encryptionPublicKey;
}

class _ActiveEnrollmentProofSigner implements ServerPairingProofSigner {
  _ActiveEnrollmentProofSigner(_ActiveSigningKey active)
    : _version = active.version,
      _delegate = Ed25519ServerPairingProofSigner(
        active.keyPair,
        active.encryptionPublicKey,
      );

  final int _version;
  final Ed25519ServerPairingProofSigner _delegate;

  @override
  Future<String> sign(
    PairingProofTranscript transcript,
    ServerPairingRole localRole,
  ) {
    final identity = localRole == ServerPairingRole.main
        ? transcript.main
        : transcript.source;
    if (identity.keyVersion != _version) {
      throw const ServerPairingApiException('MALFORMED_RESPONSE');
    }
    return _delegate.sign(transcript, localRole);
  }
}

class _AccountServerPairingTransport implements ServerPairingTransport {
  const _AccountServerPairingTransport(this._transport);

  final AccountHttpTransport _transport;

  @override
  Future<ServerPairingHttpResponse> send(
    ServerPairingHttpRequest request,
  ) async {
    final response = await _transport.send(
      AccountHttpRequest(
        method: request.method,
        path: request.path,
        headers: request.headers,
        body: request.body,
      ),
    );
    return ServerPairingHttpResponse(
      statusCode: response.statusCode,
      body: response.body,
    );
  }
}
