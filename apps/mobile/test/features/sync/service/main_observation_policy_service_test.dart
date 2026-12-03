import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/service/main_observation_policy_service.dart';

const tokens = AccountTokenSet(
  userId: 'u',
  deviceId: 'm',
  accessToken: 'a',
  refreshToken: 'r',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = tokens;
  Completer<void>? readGate;
  Completer<void>? readStarted;
  @override
  Future<AccountTokenSet?> read() async {
    if (readGate != null) {
      readStarted?.complete();
      await readGate!.future;
    }
    return value;
  }

  @override
  Future<void> write(AccountTokenSet token) async {
    value = token;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class _Gateway implements AccountApiGateway {
  String mainStatus = 'ACTIVE', sourceStatus = 'ACTIVE';
  Completer<void>? gate;
  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async {
    if (gate != null) await gate!.future;
    return [
      {
        'deviceId': 'm',
        'role': 'MAIN',
        'status': mainStatus,
        'displayName': 'Main',
        'createdAt': '2026-01-01T00:00:00Z',
      },
      {
        'deviceId': 's',
        'role': 'SOURCE',
        'status': sourceStatus,
        'displayName': 'Source',
        'createdAt': '2026-01-01T00:00:00Z',
      },
    ];
  }

  @override
  Future<void> logout(String token) async {}
  @override
  Future<Map<String, Object?>> refresh(String token) async => {
    'accessToken': 'new',
    'refreshToken': 'new-r',
    'userId': 'u',
    'deviceId': 'm',
  };
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async => {
    'tokens': {
      'accessToken': 'a',
      'refreshToken': 'r',
      'userId': 'u',
      'deviceId': 'm',
    },
  };
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Keys implements KeyLifecycleFacade {
  @override
  String get userId => 'u';
  @override
  String get deviceId => 'm';
  bool trusted = true;
  bool versionRevoked = false;
  int? checkedVersion;
  late Uint8List plaintext;
  @override
  Future<Uint8List> decryptFromPeer(SignedEnvelope envelope) async => plaintext;
  @override
  Future<DevicePublicKeyVersion> trustedPeerKey(
    String peerDeviceId, {
    int? verificationVersion,
  }) async {
    checkedVersion = verificationVersion;
    if (!trusted || versionRevoked) throw StateError('untrusted');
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

SignedEnvelope envelope({
  String senderUser = 'u',
  String sender = 's',
  String recipient = 'm',
  String type = 'mirrorline.call.incoming.v1',
}) => SignedEnvelope(
  protocolVersion: 1,
  senderUserId: senderUser,
  senderDeviceId: sender,
  recipientUserId: 'u',
  recipientDeviceId: recipient,
  senderKeyVersion: 1,
  recipientKeyVersion: 1,
  messageId: 'id',
  messageType: type,
  createdAt: 0,
  nonce: base64Encode(List.filled(12, 1)),
  ciphertext: base64Encode(List.filled(16, 1)),
  signature: base64Encode(List.filled(64, 1)),
);

class _Dao implements SyncPersistenceDao {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transport implements AccountHttpTransport {
  late SignedEnvelope value;
  final now = DateTime.now().toUtc();
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async =>
      AccountHttpResponse(
        statusCode: 200,
        body: {
          'envelopes': [
            {
              'envelopeId': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
              'acceptedAt': now.toIso8601String(),
              'expiresAt': now.add(const Duration(days: 7)).toIso8601String(),
              'envelope': jsonDecode(value.encode()),
            },
          ],
          'nextCursor': null,
        },
      );
}

void main() {
  test(
    'production resolver fences scope, role, trust, purpose and freshness',
    () async {
      final store = _Tokens();
      final gateway = _Gateway();
      final keys = _Keys();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          keyLifecycleFacadeProvider.overrideWith((ref) async => keys),
        ],
      );
      addTearDown(container.dispose);
      final now = DateTime.now().millisecondsSinceEpoch;
      final service = container.read(mainObservationPolicyServiceProvider);
      expect(
        await service.capture(ownerUserId: 'other', ownerDeviceId: 'm'),
        isNull,
      );
      final policy = (await service.capture(
        ownerUserId: 'u',
        ownerDeviceId: 'm',
      ))!;
      final transport = _Transport();
      keys.plaintext = Uint8List.fromList(
        RelayCallObservation(
          callId: 'id',
          number: '',
          contactName: '',
          observedAt: now,
          notAfter: now + 10000,
        ).encode(),
      );
      final relay = EncryptedRelayFacade(
        keys: keys,
        mailbox: RelayMailboxFacade(
          userId: 'u',
          deviceId: 'm',
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'a',
        ),
        dao: _Dao(),
        sessionCurrent: () async => true,
      );
      Future<bool> check({
        SignedEnvelope? value,
        ObservationPurpose selectedPurpose = ObservationPurpose.callObservation,
        int? expiry,
      }) async {
        transport.value = value ?? envelope();
        final scanned = (await relay.scanObservationPage(
          beforeRequest: () async {},
        )).observations.single;
        bool? result;
        try {
          await relay.processObservation(
            admissionCurrent: () => true,
            scanned,
            authorize:
                ({
                  required envelope,
                  required observedAt,
                  required notAfter,
                  required purpose,
                }) async {
                  result = await policy.authorize(
                    envelope: envelope,
                    observedAt: observedAt,
                    notAfter: expiry ?? notAfter,
                    purpose: selectedPurpose,
                  );
                  return false;
                },
          );
        } catch (_) {}
        return result ?? false;
      }

      expect(await check(), true);
      expect(keys.checkedVersion, 1);
      keys.versionRevoked = true;
      expect(await check(), false);
      keys.versionRevoked = false;
      expect(await check(value: envelope(sender: 'other')), false);
      expect(
        await check(selectedPurpose: ObservationPurpose.smsObservation),
        false,
      );
      expect(await check(expiry: now), false);
      keys.trusted = false;
      expect(await check(), false);
      keys.trusted = true;
      gateway.sourceStatus = 'REVOKED';
      expect(await check(), false);
      gateway.sourceStatus = 'ACTIVE';
      gateway.mainStatus = 'REVOKED';
      expect(await check(), false);
      gateway.mainStatus = 'ACTIVE';
      keys.plaintext = Uint8List.fromList(
        RelayCallStatus(
          callId: 'id',
          sequence: 1,
          status: 'ended',
          observedAt: now,
          notAfter: now + 10000,
        ).encode(),
      );
      Future<bool> checkUpdate({
        String sender = 's',
        String type = RelayCallStatus.messageType,
      }) async {
        transport.value = envelope(sender: sender, type: type);
        final scanned = (await relay.scanCallUpdatePage(
          beforeRequest: () async {},
        )).observations.single;
        bool? allowed;
        try {
          await relay.stageScannedCallUpdate(
            scanned,
            admissionCurrent: () => true,
            authorize:
                ({
                  required envelope,
                  required observedAt,
                  required notAfter,
                  required purpose,
                }) async {
                  allowed = await policy.authorizeCallUpdate(
                    envelope: envelope,
                    observedAt: observedAt,
                    notAfter: notAfter,
                    purpose: purpose,
                  );
                  return false;
                },
          );
        } catch (_) {}
        return allowed ?? false;
      }

      expect(await checkUpdate(), isTrue);
      expect(await checkUpdate(sender: 'other'), isFalse);
      keys.versionRevoked = true;
      expect(await checkUpdate(), isFalse);
      keys.versionRevoked = false;
      gateway.sourceStatus = 'REVOKED';
      expect(await checkUpdate(), isFalse);
      gateway.sourceStatus = 'ACTIVE';
      gateway.mainStatus = 'REVOKED';
      expect(await checkUpdate(), isFalse);
      gateway.mainStatus = 'ACTIVE';
      await account.logout();
      store.value = tokens;
      expect(await check(), false);
      await expectLater(policy.beforeRequest(), throwsStateError);
    },
  );
  test('session switch during device lookup fails closed', () async {
    final store = _Tokens();
    final gateway = _Gateway();
    final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
    final service = MainObservationPolicyService(
      account: account,
      keys: () async => _Keys(),
    );
    final policy = (await service.capture(
      ownerUserId: 'u',
      ownerDeviceId: 'm',
    ))!;
    gateway.gate = Completer<void>();
    final pending = policy.beforeRequest();
    await Future<void>.delayed(Duration.zero);
    store.value = null;
    gateway.gate!.complete();
    await expectLater(pending, throwsStateError);
  });
  test(
    'session fences reject refresh, foreign facade and logout login ABA',
    () async {
      final store = _Tokens();
      final gateway = _Gateway();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final foreign = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final lease = (await account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'm',
      ))!;
      expect(await account.authenticatedSessionCurrent(lease), true);
      expect(await foreign.authenticatedSessionCurrent(lease), false);
      await account.refresh();
      expect(await account.authenticatedSessionCurrent(lease), false);
      store.value = tokens;
      final second = (await account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'm',
      ))!;
      await account.logout();
      await account.login(
        const AccountCredentials(email: 'a@example.com', password: 'secret'),
      );
      expect(await account.authenticatedSessionCurrent(second), false);
    },
  );
  test(
    'session transition during delayed token read rejects capture',
    () async {
      final store = _Tokens()
        ..readGate = Completer<void>()
        ..readStarted = Completer<void>();
      final account = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: store,
      );
      final pending = account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'm',
      );
      await store.readStarted!.future;
      final logout = account.logout();
      store.readGate!.complete();
      store.readGate = null;
      expect(await pending, isNull);
      await logout;
    },
  );
}
