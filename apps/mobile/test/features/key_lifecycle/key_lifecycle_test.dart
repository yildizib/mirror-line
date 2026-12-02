import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_gateway.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_schedule.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';

const userId = '22222222-2222-4222-8222-222222222222';
const deviceId = '33333333-3333-4333-8333-333333333333';
const peerId = '44444444-4444-4444-8444-444444444444';

void main() {
  testWidgets('scheduler checks immediately hourly and stops on logout', (
    tester,
  ) async {
    final schedule = KeyLifecycleSchedule();
    var calls = 0;
    schedule.start(() async {
      calls++;
    });
    expect(calls, 1);
    await tester.pump(const Duration(hours: 1));
    expect(calls, 2);
    schedule.stop();
    await tester.pump(const Duration(hours: 1));
    expect(calls, 2);
  });
  late DateTime now;
  late MemoryStorage storage;
  late DeviceKeyVault vault;
  late RecordingGateway gateway;
  late KeyLifecycleFacade facade;

  setUp(() async {
    now = DateTime.utc(2026, 11, 29);
    storage = MemoryStorage();
    vault = DeviceKeyVault(
      userId: userId,
      deviceId: deviceId,
      storage: storage,
    );
    await vault.installRegisteredKeys(
      signing: await Ed25519().newKeyPairFromSeed(List.filled(32, 1)),
      encryption: await X25519().newKeyPairFromSeed(List.filled(32, 5)),
      activatedAt: now,
    );
    final record = (await vault.read())!;
    gateway = RecordingGateway({
      'userId': userId,
      'deviceId': deviceId,
      'activeKeyVersion': 1,
      'keys': (record['keys']! as List)
          .map((k) => DevicePublicKeyVersion.fromJson(map(k)).toJson())
          .toList(),
      'recoveryRequired': false,
    });
    facade = KeyLifecycleFacade(
      userId: userId,
      deviceId: deviceId,
      vault: vault,
      gateway: gateway,
      accessToken: () async => 'test-only-token',
      clock: () => now,
    );
  });

  test(
    'directory keys require joint comparison and respect overlap and recovery',
    () async {
      final peer = await DeviceKeyVault.keyRecord(
        1,
        await Ed25519().newKeyPairFromSeed(List.filled(32, 12)),
        await X25519().newKeyPairFromSeed(List.filled(32, 13)),
        DeviceKeyStatus.active,
        activatedAt: now,
      );
      final public = DevicePublicKeyVersion.fromJson(peer).toJson();
      gateway.peerResponse = {
        'userId': userId,
        'deviceId': peerId,
        'activeKeyVersion': 1,
        'keys': [public],
        'recoveryRequired': false,
      };
      await expectLater(
        facade.trustedPeerKey(peerId),
        throwsA(
          isA<KeyLifecycleException>().having(
            (error) => error.code,
            'code',
            'KEY_RECOVERY_REQUIRED',
          ),
        ),
      );
      final record = (await vault.read())!;
      record['comparedPeers'] = {
        peerId: {
          'keyVersion': 1,
          'keyFingerprint': ProtocolCrypto.pairingKeyFingerprint(
            KeyRotationCrypto.decode(public['signingPublicKey']! as String, 32),
            KeyRotationCrypto.decode(
              public['encryptionPublicKey']! as String,
              32,
            ),
          ),
        },
      };
      await vault.write(record);
      final agreement = public['encryptionPublicKey'];
      public['encryptionPublicKey'] = KeyRotationCrypto.encode(
        List.filled(32, 99),
      );
      await expectLater(
        facade.trustedPeerKey(peerId),
        throwsA(
          isA<KeyLifecycleException>().having(
            (error) => error.code,
            'code',
            'KEY_CONTINUITY_INVALID',
          ),
        ),
      );
      public['encryptionPublicKey'] = agreement;
      expect((await facade.trustedPeerKey(peerId)).keyVersion, 1);
      final recipientVault = DeviceKeyVault(
        userId: userId,
        deviceId: peerId,
        storage: storage,
      );
      final senderPublic = (gateway.server['keys'] as List).single as Map;
      await recipientVault.write({
        'activeKeyVersion': 1,
        'recoveryRequired': false,
        'keys': [peer],
        'peerPins': <String, Object?>{},
        'comparedPeers': {
          deviceId: {
            'keyVersion': 1,
            'keyFingerprint': ProtocolCrypto.pairingKeyFingerprint(
              KeyRotationCrypto.decode(
                senderPublic['signingPublicKey'] as String,
                32,
              ),
              KeyRotationCrypto.decode(
                senderPublic['encryptionPublicKey'] as String,
                32,
              ),
            ),
          },
        },
      });
      final recipientGateway = RecordingGateway(gateway.peerResponse!)
        ..peerResponse = gateway.server;
      final recipient = KeyLifecycleFacade(
        userId: userId,
        deviceId: peerId,
        vault: recipientVault,
        gateway: recipientGateway,
        accessToken: () async => 'recipient-qa-token',
        clock: () => now,
      );
      gateway.offline = true;
      final envelope = await facade.encryptForPeer(
        peerDeviceId: peerId,
        messageType: 'qa.event',
        plaintext: utf8.encode('offline payload'),
      );
      final original = (await vault.read())!;
      final recovery = Map<String, Object?>.from(original)
        ..['recoveryRequired'] = true;
      await vault.write(recovery);
      await expectLater(
        facade.encryptForPeer(
          peerDeviceId: peerId,
          messageType: 'qa.event',
          plaintext: [1],
        ),
        fails('KEY_RECOVERY_REQUIRED'),
      );
      final noComparison = Map<String, Object?>.from(original)
        ..['comparedPeers'] = <String, Object?>{};
      await vault.write(noComparison);
      await expectLater(
        facade.encryptForPeer(
          peerDeviceId: peerId,
          messageType: 'qa.event',
          plaintext: [1],
        ),
        fails('KEY_RECOVERY_REQUIRED'),
      );
      await vault.write(original);
      gateway.offline = false;
      expect(
        utf8.decode(await recipient.decryptFromPeer(envelope)),
        'offline payload',
      );
      await expectLater(
        recipient.decryptFromPeer(
          envelope.withSignature(base64Encode(List.filled(64, 0))),
        ),
        throwsA(
          isA<KeyLifecycleException>().having(
            (error) => error.code,
            'code',
            'ENVELOPE_SIGNATURE_INVALID',
          ),
        ),
      );
      public['status'] = 'RETIRING';
      public['verificationEndsAt'] = now
          .add(const Duration(days: 14))
          .toIso8601String();
      expect(
        (await facade.trustedPeerKey(peerId, verificationVersion: 1)).status,
        DeviceKeyStatus.retiring,
      );
      await expectLater(
        facade.trustedPeerKey(peerId),
        throwsA(isA<KeyLifecycleException>()),
      );
      now = now.add(const Duration(days: 14));
      await expectLater(
        facade.trustedPeerKey(peerId, verificationVersion: 1),
        throwsA(isA<KeyLifecycleException>()),
      );
      gateway.peerResponse!['recoveryRequired'] = true;
      await expectLater(
        facade.trustedPeerKey(peerId, verificationVersion: 1),
        throwsA(
          isA<KeyLifecycleException>().having(
            (error) => error.code,
            'code',
            'KEY_RECOVERY_REQUIRED',
          ),
        ),
      );
    },
  );

  test(
    'concurrent registration installs exactly one immutable key set',
    () async {
      final concurrentStorage = MemoryStorage();
      final first = DeviceKeyVault(
        userId: userId,
        deviceId: deviceId,
        storage: concurrentStorage,
      );
      final second = DeviceKeyVault(
        userId: userId,
        deviceId: deviceId,
        storage: concurrentStorage,
      );
      final firstSigning = await Ed25519().newKeyPairFromSeed(
        List.filled(32, 41),
      );
      final secondSigning = await Ed25519().newKeyPairFromSeed(
        List.filled(32, 42),
      );

      final results = await Future.wait([
        _registrationResult(
          first,
          signing: firstSigning,
          encryption: await X25519().newKeyPairFromSeed(List.filled(32, 43)),
          activatedAt: now,
        ),
        _registrationResult(
          second,
          signing: secondSigning,
          encryption: await X25519().newKeyPairFromSeed(List.filled(32, 44)),
          activatedAt: now,
        ),
      ]);

      expect(results.whereType<String>(), ['installed']);
      expect(
        results.whereType<KeyLifecycleException>().single.code,
        'KEY_ROTATION_CONFLICT',
      );
      final saved = map(((await first.read())!['keys']! as List).single);
      expect(
        saved['signingPublicKey'],
        KeyRotationCrypto.encode((await firstSigning.extractPublicKey()).bytes),
      );
      expect(map(((await second.read())!['keys']! as List).single), saved);
    },
  );

  test(
    'Node vector agrees on canonical bytes both proofs and peer ACK',
    () async {
      final fixture = map(
        jsonDecode(
          File(
            '../../protocol-fixtures/key-rotation-v1.json',
          ).readAsStringSync(),
        ),
      );
      final proposal = map(fixture['proposal']);
      final bytes = KeyRotationCrypto.proposalBytes(proposal);
      expect(hex(bytes), fixture['proposalBytesHex']);
      expect(
        await KeyRotationCrypto.verify(
          fixture['oldSigningPublicKey']! as String,
          bytes,
          fixture['oldSignature']! as String,
        ),
        isTrue,
      );
      expect(
        await KeyRotationCrypto.verify(
          proposal['signingPublicKey']! as String,
          bytes,
          fixture['newSignature']! as String,
        ),
        isTrue,
      );
      final ackBytes = KeyRotationCrypto.acknowledgementBytes(
        proposal: proposal,
        peerDeviceId: peerId,
        peerKeyVersion: 1,
        trustConfirmed: false,
      );
      expect(hex(ackBytes), fixture['acknowledgementBytesHex']);
      expect(
        await KeyRotationCrypto.verify(
          fixture['peerSigningPublicKey']! as String,
          ackBytes,
          fixture['acknowledgementSignature']! as String,
        ),
        isTrue,
      );
      final tampered = {...proposal, 'reason': 'EMERGENCY'};
      expect(
        await KeyRotationCrypto.verify(
          fixture['oldSigningPublicKey']! as String,
          KeyRotationCrypto.proposalBytes(tampered),
          fixture['oldSignature']! as String,
        ),
        isFalse,
      );
    },
  );

  test(
    '90 day clock boundary schedules once and both proofs are real',
    () async {
      now = now
          .add(const Duration(days: 90))
          .subtract(const Duration(seconds: 1));
      await facade.rotateIfDue();
      expect(gateway.proposals, isEmpty);
      now = now.add(const Duration(seconds: 1));
      final state = await facade.rotateIfDue();
      expect(state.pendingRotationId, isNotNull);
      final request = gateway.proposals.single;
      final proposal = map(request['proposal']);
      final old = DevicePublicKeyVersion.fromJson(
        map((gateway.server['keys']! as List).first),
      );
      final bytes = KeyRotationCrypto.proposalBytes(proposal);
      expect(
        await KeyRotationCrypto.verify(
          old.signingPublicKey,
          bytes,
          request['oldSignature']! as String,
        ),
        isTrue,
      );
      expect(
        await KeyRotationCrypto.verify(
          proposal['signingPublicKey']! as String,
          bytes,
          request['newSignature']! as String,
        ),
        isTrue,
      );
      expect(proposal['reason'], 'SCHEDULED');
      expect(jsonEncode(request), isNot(contains('Seed')));
    },
  );

  test('offline and restarted facade retry exact persisted proposal', () async {
    gateway.offline = true;
    await expectLater(
      facade.rotate(KeyRotationReason.manual),
      fails('NETWORK_UNAVAILABLE'),
    );
    final saved = map((await vault.read())!['pendingRequest']);
    final restarted = KeyLifecycleFacade(
      userId: userId,
      deviceId: deviceId,
      vault: vault,
      gateway: gateway,
      accessToken: () async => 'test-only-token',
      clock: () => now,
    );
    gateway.offline = false;
    await restarted.rotate(KeyRotationReason.manual);
    expect(gateway.proposals, [saved, saved]);
    expect(((await vault.read())!['keys']! as List), hasLength(2));
  });

  test(
    'concurrent manual actions serialize and use one next version',
    () async {
      final secondFacade = KeyLifecycleFacade(
        userId: userId,
        deviceId: deviceId,
        vault: DeviceKeyVault(
          userId: userId,
          deviceId: deviceId,
          storage: storage,
        ),
        gateway: gateway,
        accessToken: () async => 'token',
        clock: () => now,
      );
      await Future.wait([
        facade.rotate(KeyRotationReason.manual),
        secondFacade.rotate(KeyRotationReason.manual),
        facade.rotate(KeyRotationReason.manual),
      ]);
      expect(gateway.proposals.map(jsonEncode).toSet(), hasLength(1));
      expect((await facade.state()).keys, hasLength(2));
    },
  );

  test(
    'activation agreement removes old signing seed and overlap ends exactly',
    () async {
      await facade.rotate(KeyRotationReason.manual);
      gateway.activate(now);
      final active = await facade.synchronize();
      expect(active.keys.map((k) => k.status), [
        DeviceKeyStatus.retiring,
        DeviceKeyStatus.active,
      ]);
      var old = map(((await vault.read())!['keys']! as List).first);
      expect(old.containsKey('signingSeed'), isFalse);
      expect(old.containsKey('encryptionSeed'), isTrue);
      now = now.add(const Duration(days: 14));
      expect((await facade.state()).keys.first.status, DeviceKeyStatus.retired);
      old = map(((await vault.read())!['keys']! as List).first);
      expect(old.containsKey('encryptionSeed'), isFalse);
      expect((await facade.state()).keys.first.canVerifyAt(now), isFalse);
    },
  );

  test(
    'emergency destroys compromised secrets before offline network call',
    () async {
      gateway.offline = true;
      await expectLater(
        facade.rotate(KeyRotationReason.emergency),
        fails('NETWORK_UNAVAILABLE'),
      );
      final record = (await vault.read())!;
      final old = map((record['keys']! as List).first);
      expect(old['status'], 'REVOKED');
      expect(old.containsKey('signingSeed'), isFalse);
      expect(old.containsKey('encryptionSeed'), isFalse);
      expect((await facade.state()).recoveryRequired, isTrue);
      gateway.offline = false;
      await facade.rotate(KeyRotationReason.emergency);
      expect(gateway.proposals.map(jsonEncode).toSet(), hasLength(1));
    },
  );

  test(
    'server replacement and version downgrade cannot rewrite local keys',
    () async {
      gateway.server['activeKeyVersion'] = 0;
      await expectLater(facade.synchronize(), fails('KEY_VERSION_INVALID'));
      gateway.server['activeKeyVersion'] = 1;
      final remote = map((gateway.server['keys']! as List).first);
      remote['signingPublicKey'] = KeyRotationCrypto.encode(List.filled(32, 7));
      gateway.server['keys'] = [remote];
      await expectLater(facade.synchronize(), fails('KEY_CONTINUITY_INVALID'));
      expect((await facade.state()).activeKeyVersion, 1);
    },
  );

  test(
    'missing old private key requires recovery and never generates fallback',
    () async {
      final record = (await vault.read())!;
      final keys = (record['keys']! as List).map(map).toList();
      keys.first.remove('signingSeed');
      record['keys'] = keys;
      await vault.write(record);
      await expectLater(
        facade.rotate(KeyRotationReason.emergency),
        fails('KEY_RECOVERY_REQUIRED'),
      );
      expect(gateway.proposals, isEmpty);
      expect((await facade.state()).keys, hasLength(1));
    },
  );

  test(
    'peer continuity requires pinned trust and both untampered proofs',
    () async {
      final fixture = map(
        jsonDecode(
          File(
            '../../protocol-fixtures/key-rotation-v1.json',
          ).readAsStringSync(),
        ),
      );
      final proposal = map(fixture['proposal']);
      // Our fixture rotates deviceId; use a second facade as the peer.
      final peerVault = DeviceKeyVault(
        userId: userId,
        deviceId: peerId,
        storage: storage,
      );
      await peerVault.installRegisteredKeys(
        signing: await Ed25519().newKeyPairFromSeed(List.filled(32, 3)),
        encryption: await X25519().newKeyPair(),
        activatedAt: now,
      );
      final peer = KeyLifecycleFacade(
        userId: userId,
        deviceId: peerId,
        vault: peerVault,
        gateway: gateway,
        accessToken: () async => 'test-token',
        clock: () => now,
      );
      gateway.rotationResponse = {
        'rotation': {
          'proposal': proposal,
          'state': 'PENDING',
          'oldSignature': fixture['oldSignature'],
          'newSignature': fixture['newSignature'],
        },
      };
      final id = proposal['rotationId']! as String;
      await expectLater(
        peer.acknowledgePeerRotation(id),
        fails('KEY_RECOVERY_REQUIRED'),
      );
      await peer.pinComparedPeer(
        peerDeviceId: deviceId,
        key: DevicePublicKeyVersion(
          keyVersion: 1,
          status: DeviceKeyStatus.active,
          signingPublicKey: fixture['oldSigningPublicKey']! as String,
          encryptionPublicKey: KeyRotationCrypto.encode(List.filled(32, 5)),
        ),
        comparisonConfirmed: true,
      );
      final rotation = map(gateway.rotationResponse!['rotation']);
      gateway.rotationResponse = {
        'rotation': {...rotation, 'newSignature': fixture['oldSignature']},
      };
      await expectLater(
        peer.acknowledgePeerRotation(id),
        fails('KEY_CONTINUITY_INVALID'),
      );
      expect(gateway.acknowledgements, isEmpty);
      gateway.rotationResponse = {'rotation': rotation};
      await peer.acknowledgePeerRotation(id);
      expect(
        gateway.acknowledgements.single['signature'],
        fixture['acknowledgementSignature'],
      );
      await peer.acknowledgePeerRotation(id);
      expect(gateway.acknowledgements, hasLength(2));

      // A fresh paired peer can discover and verify the same rotation
      // directly from the authenticated key directory.
      final peerRecord = (await peerVault.read())!;
      final oldKey = DevicePublicKeyVersion(
        keyVersion: 1,
        status: DeviceKeyStatus.active,
        signingPublicKey: fixture['oldSigningPublicKey']! as String,
        encryptionPublicKey: KeyRotationCrypto.encode(List.filled(32, 5)),
      );
      peerRecord['comparedPeers'] = {
        deviceId: {
          'keyVersion': 1,
          'keyFingerprint': ProtocolCrypto.pairingKeyFingerprint(
            KeyRotationCrypto.decode(oldKey.signingPublicKey, 32),
            KeyRotationCrypto.decode(oldKey.encryptionPublicKey, 32),
          ),
        },
      };
      await peerVault.write(peerRecord);
      final nextKey = DevicePublicKeyVersion(
        keyVersion: 2,
        status: DeviceKeyStatus.pending,
        signingPublicKey: proposal['signingPublicKey']! as String,
        encryptionPublicKey: proposal['encryptionPublicKey']! as String,
      );
      gateway.peerResponse = {
        'userId': userId,
        'deviceId': deviceId,
        'activeKeyVersion': 1,
        'recoveryRequired': false,
        'keys': [oldKey.toJson(), nextKey.toJson()],
        'rotations': [
          {
            'rotation': rotation,
            'requiredPeers': [
              {'deviceId': peerId, 'waived': false, 'acknowledged': false},
            ],
          },
        ],
      };
      expect((await peer.trustedPeerKey(deviceId)).keyVersion, 1);
      expect(gateway.acknowledgements, hasLength(3));
      gateway.peerResponse!['activeKeyVersion'] = 2;
      gateway.peerResponse!['keys'] = [
        {
          ...oldKey.toJson(),
          'status': 'RETIRING',
          'verificationEndsAt': now
              .add(const Duration(days: 14))
              .toIso8601String(),
        },
        {...nextKey.toJson(), 'status': 'ACTIVE'},
      ];
      gateway.peerResponse!['rotations'] = [
        {
          'rotation': {...rotation, 'state': 'ACTIVE'},
          'requiredPeers': [
            {'deviceId': peerId, 'waived': false, 'acknowledged': true},
          ],
        },
      ];
      expect((await peer.trustedPeerKey(deviceId)).keyVersion, 2);
      expect(
        (await peer.trustedPeerKey(deviceId, verificationVersion: 1)).status,
        DeviceKeyStatus.retiring,
      );

      final pinsBeforeRejectedRotation = jsonEncode(
        (await peerVault.read())!['peerPins'],
      );
      gateway.rotationResponse = {
        'rotation': {...rotation, 'state': 'REVOKED'},
      };
      await expectLater(
        peer.acknowledgePeerRotation(id),
        fails('KEY_VERSION_INVALID'),
      );
      expect(
        jsonEncode((await peerVault.read())!['peerPins']),
        pinsBeforeRejectedRotation,
      );

      gateway.rotationResponse = {
        'rotation': {
          ...rotation,
          'proposal': {...proposal, 'protocolVersion': 2},
        },
      };
      await expectLater(
        peer.acknowledgePeerRotation(id),
        fails('KEY_CONTINUITY_INVALID'),
      );
      expect(
        jsonEncode((await peerVault.read())!['peerPins']),
        pinsBeforeRejectedRotation,
      );
    },
  );

  test(
    'HTTP adapter uses bearer and stable errors without private fields',
    () async {
      final transport = RecordingTransport();
      final http = HttpKeyLifecycleGateway(transport);
      await http.propose('token', {'proposal': <String, Object?>{}});
      expect(transport.requests.single.path, '/v1/key-rotations');
      expect(
        transport.requests.single.headers['authorization'],
        'Bearer token',
      );
      transport.response = const AccountHttpResponse(
        statusCode: 409,
        body: {'code': 'KEY_RECOVERY_REQUIRED'},
      );
      await expectLater(http.keys('token'), fails('KEY_RECOVERY_REQUIRED'));
    },
  );
}

Matcher fails(String code) =>
    throwsA(isA<KeyLifecycleException>().having((e) => e.code, 'code', code));

Future<Object> _registrationResult(
  DeviceKeyVault vault, {
  required SimpleKeyPair signing,
  required SimpleKeyPair encryption,
  required DateTime activatedAt,
}) async {
  try {
    await vault.installRegisteredKeys(
      signing: signing,
      encryption: encryption,
      activatedAt: activatedAt,
    );
    return 'installed';
  } on KeyLifecycleException catch (error) {
    return error;
  }
}

Map<String, Object?> map(Object? v) => Map<String, Object?>.from(v! as Map);
String hex(List<int> b) =>
    b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

class MemoryStorage implements SecureKeyValueStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class RecordingGateway implements KeyLifecycleGateway {
  RecordingGateway(this.server);
  final Map<String, Object?> server;
  final proposals = <Map<String, Object?>>[];
  final acknowledgements = <Map<String, Object?>>[];
  Map<String, Object?>? rotationResponse;
  bool offline = false;

  @override
  Future<Map<String, Object?>> keys(String token) async {
    if (offline) throw const KeyLifecycleException('NETWORK_UNAVAILABLE');
    return server;
  }

  Map<String, Object?>? peerResponse;

  @override
  Future<Map<String, Object?>> peerKeys(String token, String deviceId) async {
    if (offline) throw const KeyLifecycleException('NETWORK_UNAVAILABLE');
    return peerResponse!;
  }

  @override
  Future<Map<String, Object?>> propose(
    String token,
    Map<String, Object?> request,
  ) async {
    proposals.add(request);
    if (offline) throw const KeyLifecycleException('NETWORK_UNAVAILABLE');
    final p = map(request['proposal']);
    final keys = (server['keys']! as List).map(map).toList();
    if (!keys.any((k) => k['keyVersion'] == p['nextKeyVersion'])) {
      if (p['reason'] == 'EMERGENCY') {
        keys.first['status'] = 'REVOKED';
        server['recoveryRequired'] = true;
      }
      keys.add({
        'keyVersion': p['nextKeyVersion'],
        'status': 'PENDING',
        'signingPublicKey': p['signingPublicKey'],
        'encryptionPublicKey': p['encryptionPublicKey'],
        'activatedAt': null,
        'verificationEndsAt': null,
      });
      server['keys'] = keys;
    }
    return {};
  }

  void activate(DateTime now) {
    final keys = (server['keys']! as List).map(map).toList();
    keys.first['status'] = 'RETIRING';
    keys.first['verificationEndsAt'] = now
        .add(const Duration(days: 14))
        .toIso8601String();
    keys.last['status'] = 'ACTIVE';
    keys.last['activatedAt'] = now.toIso8601String();
    server['keys'] = keys;
    server['activeKeyVersion'] = 2;
  }

  @override
  Future<Map<String, Object?>> rotation(
    String token,
    String rotationId,
  ) async => rotationResponse!;
  @override
  Future<Map<String, Object?>> acknowledge(
    String token,
    String rotationId,
    Map<String, Object?> request,
  ) async {
    acknowledgements.add(request);
    return {};
  }
}

class RecordingTransport implements AccountHttpTransport {
  final requests = <AccountHttpRequest>[];
  AccountHttpResponse response = const AccountHttpResponse(
    statusCode: 200,
    body: {},
  );
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    return response;
  }
}
