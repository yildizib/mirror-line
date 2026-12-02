import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_gateway.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_schedule.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:uuid/uuid.dart';

/// Product boundary. UI services receive public state and actions only.
/// Reconnect/resume calls [rotateIfDue]; no timer or network work lives in UI.
class KeyLifecycleFacade {
  KeyLifecycleFacade({
    required this.userId,
    required this.deviceId,
    required this._vault,
    required this._gateway,
    required this._accessToken,
    DateTime Function()? clock,
    String Function()? rotationId,
  }) : _clock = clock ?? DateTime.now,
       _rotationId = rotationId ?? const Uuid().v4;

  final String userId;
  final String deviceId;
  final DeviceKeyVault _vault;
  final KeyLifecycleGateway _gateway;
  final Future<String> Function() _accessToken;
  final DateTime Function() _clock;
  final String Function() _rotationId;
  final _schedule = KeyLifecycleSchedule();

  /// Session composition starts this after registration and stops it at logout.
  /// Offline checks retain the durable proposal and retry at the next tick.
  void startScheduling({
    required void Function(KeyLifecycleException) onFailure,
  }) {
    _schedule.start(() async {
      try {
        await rotateIfDue();
        await _exclusive(() async {
          final record = await _record();
          for (final peer in _map(
            record['comparedPeers'] ?? <String, Object?>{},
          ).keys) {
            try {
              await _trustedPeerKey(peer);
            } on KeyLifecycleException catch (error) {
              onFailure(error);
            }
          }
        });
      } on KeyLifecycleException catch (error) {
        onFailure(error);
      }
    });
  }

  void stopScheduling() => _schedule.stop();

  Future<DeviceKeyLifecycleState> state() => _exclusive(() async {
    final record = await _record();
    _expire(record);
    await _vault.write(record);
    return _state(record);
  });

  Future<DeviceKeyLifecycleState> synchronize() => _exclusive(_synchronize);

  /// Directory state controls lifetime, but public key material must match a
  /// locally compared initial fingerprint or an authenticated continuity pin.
  Future<DevicePublicKeyVersion> trustedPeerKey(
    String peerDeviceId, {
    int? verificationVersion,
  }) => _exclusive(
    () =>
        _trustedPeerKey(peerDeviceId, verificationVersion: verificationVersion),
  );

  /// Public metadata for an envelope already created or verified by this
  /// facade. This does not confer permission to use an historical key.
  Future<DevicePublicKeyVersion> publicKeyForPersistence(
    String ownerDeviceId,
    int version,
  ) => _exclusive(() async {
    final record = await _record();
    if (ownerDeviceId == deviceId) {
      return DevicePublicKeyVersion.fromJson(
        _keys(record).singleWhere((key) => key['keyVersion'] == version),
      );
    }
    final pin = _map(_map(record['peerPins'])[ownerDeviceId]);
    return DevicePublicKeyVersion.fromJson(
      _map(_map(pin['keys'])[version.toString()]),
    );
  });

  Future<DevicePublicKeyVersion> _trustedPeerKey(
    String peerDeviceId, {
    int? verificationVersion,
  }) async {
    if (peerDeviceId == deviceId) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    final record = await _record();
    if (record['recoveryRequired'] == true) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    final Map<String, Object?> remote;
    try {
      remote = await _gateway.peerKeys(await _accessToken(), peerDeviceId);
    } on KeyLifecycleException catch (error) {
      if (error.code == 'DEVICE_NOT_FOUND') {
        await _blockPeer(record, peerDeviceId);
      }
      rethrow;
    }
    if (remote['userId'] != userId || remote['deviceId'] != peerDeviceId) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    if (remote['recoveryRequired'] != false) {
      await _blockPeer(record, peerDeviceId);
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    final keys = (remote['keys'] as List)
        .map((value) => DevicePublicKeyVersion.fromJson(_map(value)))
        .toList();
    final pins = _map(record['peerPins']);
    final evidence = _map((record['comparedPeers'] as Map?)?[peerDeviceId]);
    final existingPin = pins[peerDeviceId];
    if (existingPin == null ||
        _map(existingPin)['comparisonFingerprint'] !=
            evidence['keyFingerprint']) {
      final compared = keys
          .where((key) => key.keyVersion == evidence['keyVersion'])
          .singleOrNull;
      if (compared == null ||
          ProtocolCrypto.pairingKeyFingerprint(
                KeyRotationCrypto.decode(compared.signingPublicKey, 32),
                KeyRotationCrypto.decode(compared.encryptionPublicKey, 32),
              ) !=
              evidence['keyFingerprint']) {
        throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
      }
      pins[peerDeviceId] = {
        'keyVersion': compared.keyVersion,
        'comparisonFingerprint': evidence['keyFingerprint'],
        'keys': {compared.keyVersion.toString(): compared.toJson()},
      };
      record['peerPins'] = pins;
      await _vault.write(record);
    }
    var pin = _map(pins[peerDeviceId]);
    // The directory may advertise rotations, but only a dual-signed chain
    // extending the compared version can install a replacement.
    for (final view in (remote['rotations'] as List?) ?? const []) {
      final rotation = _map(_map(view)['rotation']);
      final proposal = _map(rotation['proposal']);
      if (proposal['deviceId'] != peerDeviceId ||
          proposal['userId'] != userId) {
        throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
      }
      if (proposal['previousKeyVersion'] != pin['keyVersion'] &&
          proposal['nextKeyVersion'] != pin['keyVersion']) {
        continue;
      }
      if (proposal['reason'] == 'EMERGENCY' ||
          !{'PENDING', 'ACTIVE', 'COMPLETED'}.contains(rotation['state'])) {
        continue;
      }
      final needsAck = (_map(view)['requiredPeers'] as List)
          .map(_map)
          .any(
            (peer) =>
                peer['deviceId'] == deviceId &&
                peer['waived'] == false &&
                peer['acknowledged'] == false,
          );
      if (needsAck || proposal['nextKeyVersion'] != pin['keyVersion']) {
        await _acceptPeerRotation(
          record,
          rotation,
          acknowledge: needsAck,
          recoveryComparisonConfirmed: false,
        );
        pin = _map(_map(record['peerPins'])[peerDeviceId]);
        pins[peerDeviceId] = pin;
      }
    }
    final versions = _map(pin['keys']);
    final selectedVersion = verificationVersion ?? remote['activeKeyVersion'];
    final selected = keys
        .where((key) => key.keyVersion == selectedVersion)
        .singleOrNull;
    if (selected == null ||
        (verificationVersion == null
            ? selected.status != DeviceKeyStatus.active
            : !selected.canVerifyAt(_clock()))) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    final trusted = _map(versions[selected.keyVersion.toString()]);
    if (trusted['signingPublicKey'] != selected.signingPublicKey ||
        trusted['encryptionPublicKey'] != selected.encryptionPublicKey) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    if (trusted['status'] != null &&
        !_transitionAllowed(
          DevicePublicKeyVersion.fromJson(trusted).status,
          selected.status,
        )) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    if (selected.status == DeviceKeyStatus.active &&
        pin['activeKeyVersion'] is int &&
        selected.keyVersion < (pin['activeKeyVersion']! as int)) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    // Cache only a verified version and its last observed lifetime, to allow
    // encrypting an offline outbox item. Admission still checks live policy.
    versions[selected.keyVersion.toString()] = selected.toJson();
    if (selected.status == DeviceKeyStatus.active) {
      pin['activeKeyVersion'] = selected.keyVersion;
    }
    pin['keys'] = versions;
    pin['blocked'] = false;
    pins[peerDeviceId] = pin;
    record['peerPins'] = pins;
    await _vault.write(record);
    return selected;
  }

  Future<void> _blockPeer(
    Map<String, Object?> record,
    String peerDeviceId,
  ) async {
    final pins = _map(record['peerPins']);
    if (pins[peerDeviceId] == null) return;
    final pin = _map(pins[peerDeviceId]);
    pin['blocked'] = true;
    pins[peerDeviceId] = pin;
    record['peerPins'] = pins;
    await _vault.write(record);
  }

  Future<SignedEnvelope> encryptForPeer({
    required String peerDeviceId,
    required String messageType,
    required List<int> plaintext,
  }) => _exclusive(() async {
    DevicePublicKeyVersion peer;
    try {
      await _synchronize();
      peer = await _trustedPeerKey(peerDeviceId);
    } on KeyLifecycleException catch (error) {
      if (error.code != 'NETWORK_UNAVAILABLE') rethrow;
      final record = await _record();
      final pin = _map(_map(record['peerPins'])[peerDeviceId]);
      final evidence = _map((record['comparedPeers'] as Map?)?[peerDeviceId]);
      final fingerprint = evidence['keyFingerprint'];
      final comparedVersion = evidence['keyVersion'];
      if (record['recoveryRequired'] != false ||
          fingerprint is! String ||
          fingerprint.isEmpty ||
          comparedVersion is! int ||
          comparedVersion < 1 ||
          pin['comparisonFingerprint'] != fingerprint) {
        throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
      }
      final compared = _map(_map(pin['keys'])[comparedVersion.toString()]);
      if (compared.isEmpty ||
          ProtocolCrypto.pairingKeyFingerprint(
                KeyRotationCrypto.decode(
                  compared['signingPublicKey'] as String,
                  32,
                ),
                KeyRotationCrypto.decode(
                  compared['encryptionPublicKey'] as String,
                  32,
                ),
              ) !=
              fingerprint) {
        throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
      }
      if (pin['blocked'] == true) {
        throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
      }
      peer = DevicePublicKeyVersion.fromJson(
        _map(_map(pin['keys'])[pin['activeKeyVersion'].toString()]),
      );
      if (peer.status != DeviceKeyStatus.active) {
        throw const KeyLifecycleException('KEY_VERSION_INVALID');
      }
    }
    final record = await _record();
    final localVersion = record['activeKeyVersion']! as int;
    final local = _localKey(record, localVersion, signing: true);
    final unsigned = SignedEnvelope(
      protocolVersion: SignedEnvelope.version,
      senderUserId: userId,
      senderDeviceId: deviceId,
      recipientUserId: userId,
      recipientDeviceId: peerDeviceId,
      senderKeyVersion: localVersion,
      recipientKeyVersion: peer.keyVersion,
      messageId: const Uuid().v4(),
      messageType: messageType,
      createdAt: _clock().millisecondsSinceEpoch,
      nonce: base64Encode(AesGcm.with256bits().newNonce()),
      ciphertext: '',
      signature: '',
    );
    if (plaintext.length > SignedEnvelope.maxCiphertextSize - 16) {
      throw const KeyLifecycleException('ENVELOPE_INVALID');
    }
    final sharedKey = await _directionalKey(unsigned, local, peer);
    final encrypted = await ProtocolCrypto.encryptAesGcm(
      key: sharedKey,
      plaintext: plaintext,
      envelope: unsigned,
    );
    final signing = await Ed25519().newKeyPairFromSeed(
      KeyRotationCrypto.decode(local['signingSeed']! as String, 32),
    );
    if (KeyRotationCrypto.encode((await signing.extractPublicKey()).bytes) !=
        local['signingPublicKey']) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    return ProtocolCrypto.signEnvelope(
      unsigned.withCiphertext(
        base64Encode([...encrypted.ciphertext, ...encrypted.tag]),
      ),
      signing,
    );
  });

  Future<Uint8List> decryptFromPeer(SignedEnvelope envelope) =>
      _exclusive(() async {
        envelope.validate();
        if (envelope.recipientUserId != userId ||
            envelope.recipientDeviceId != deviceId ||
            envelope.senderUserId != userId) {
          throw const KeyLifecycleException('ENVELOPE_INVALID');
        }
        await _synchronize();
        final peer = await _trustedPeerKey(
          envelope.senderDeviceId,
          verificationVersion: envelope.senderKeyVersion,
        );
        final local = _localKey(
          await _record(),
          envelope.recipientKeyVersion,
          signing: false,
        );
        if (!await ProtocolCrypto.verifyEnvelope(
          envelope,
          SimplePublicKey(
            KeyRotationCrypto.decode(peer.signingPublicKey, 32),
            type: KeyPairType.ed25519,
          ),
        )) {
          throw const KeyLifecycleException('ENVELOPE_SIGNATURE_INVALID');
        }
        return ProtocolCrypto.decryptAesGcm(
          key: await _directionalKey(envelope, local, peer),
          envelope: envelope,
        );
      });

  Map<String, Object?> _localKey(
    Map<String, Object?> record,
    int version, {
    required bool signing,
  }) {
    if (record['recoveryRequired'] == true) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    final key = _keys(
      record,
    ).where((value) => value['keyVersion'] == version).singleOrNull;
    if (key == null || key['encryptionSeed'] == null) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    final public = DevicePublicKeyVersion.fromJson(key);
    if (signing
        ? public.status != DeviceKeyStatus.active || key['signingSeed'] == null
        : !public.canVerifyAt(_clock())) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    return key;
  }

  Future<SecretKey> _directionalKey(
    SignedEnvelope envelope,
    Map<String, Object?> local,
    DevicePublicKeyVersion peer,
  ) async {
    final agreement = await X25519().newKeyPairFromSeed(
      KeyRotationCrypto.decode(local['encryptionSeed']! as String, 32),
    );
    if (KeyRotationCrypto.encode((await agreement.extractPublicKey()).bytes) !=
        local['encryptionPublicKey']) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    final shared = await ProtocolCrypto.x25519SharedSecret(
      agreement,
      SimplePublicKey(
        KeyRotationCrypto.decode(peer.encryptionPublicKey, 32),
        type: KeyPairType.x25519,
      ),
    );
    return ProtocolCrypto.deriveDirectionalKey(
      sharedSecret: shared,
      senderUserId: envelope.senderUserId,
      senderDeviceId: envelope.senderDeviceId,
      recipientUserId: envelope.recipientUserId,
      recipientDeviceId: envelope.recipientDeviceId,
      senderKeyVersion: envelope.senderKeyVersion,
      recipientKeyVersion: envelope.recipientKeyVersion,
      messageId: envelope.messageId,
    );
  }

  Future<DeviceKeyLifecycleState> rotateIfDue() => _exclusive(() async {
    final state = await _synchronize();
    final record = await _record();
    if (record['pendingRequest'] != null) return _submit(record);
    if (!state.rotationDue(_clock())) return state;
    return _rotate(KeyRotationReason.scheduled);
  });

  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason) =>
      _exclusive(() => _rotate(reason));

  Future<DeviceKeyLifecycleState> _rotate(KeyRotationReason reason) async {
    final record = await _record();
    _expire(record);
    if (record['pendingRequest'] != null) {
      final pending = _map(record['pendingRequest']);
      if (_map(pending['proposal'])['reason'] != reason.name.toUpperCase()) {
        throw const KeyLifecycleException('KEY_ROTATION_CONFLICT');
      }
      return _submit(record);
    }
    final keys = _keys(record);
    final active = keys.where((k) => k['status'] == 'ACTIVE').singleOrNull;
    if (active == null || active['signingSeed'] == null) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    if (reason == KeyRotationReason.scheduled &&
        !_state(record).rotationDue(_clock())) {
      throw const KeyLifecycleException('KEY_ROTATION_NOT_DUE');
    }
    final previous = active['keyVersion']! as int;
    final next = await DeviceKeyVault.generatePending(previous + 1);
    final proposal = <String, Object?>{
      'rotationId': _rotationId(),
      'userId': userId,
      'deviceId': deviceId,
      'previousKeyVersion': previous,
      'nextKeyVersion': previous + 1,
      'signingPublicKey': next['signingPublicKey'],
      'encryptionPublicKey': next['encryptionPublicKey'],
      'reason': reason.name.toUpperCase(),
      'protocolVersion': 1,
    };
    final bytes = KeyRotationCrypto.proposalBytes(proposal);
    final request = <String, Object?>{
      'proposal': proposal,
      'oldSignature': await KeyRotationCrypto.sign(
        KeyRotationCrypto.decode(active['signingSeed']! as String, 32),
        bytes,
      ),
      'newSignature': await KeyRotationCrypto.sign(
        KeyRotationCrypto.decode(next['signingSeed']! as String, 32),
        bytes,
      ),
    };
    if (reason == KeyRotationReason.emergency) {
      for (final key in keys) {
        key['status'] = 'REVOKED';
        key.remove('signingSeed');
        key.remove('encryptionSeed');
      }
      record['recoveryRequired'] = true;
    }
    record['keys'] = [...keys, next];
    record['pendingRequest'] = request;
    // Persist keys + exact public request before network I/O; lost responses and
    // process restarts retry identical proofs instead of generating a new key.
    await _vault.write(record);
    return _submit(record);
  }

  Future<DeviceKeyLifecycleState> _submit(Map<String, Object?> record) async {
    await _gateway.propose(
      await _accessToken(),
      _map(record['pendingRequest']),
    );
    return _synchronize();
  }

  Future<DeviceKeyLifecycleState> _synchronize() async {
    final record = await _record();
    final server = await _gateway.keys(await _accessToken());
    if (server['userId'] != userId ||
        server['deviceId'] != deviceId ||
        server['activeKeyVersion'] is! int ||
        (server['activeKeyVersion']! as int) <
            (record['activeKeyVersion']! as int)) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    final local = _keys(record);
    final remote = (server['keys']! as List).map(_map).toList();
    final updated = <Map<String, Object?>>[];
    for (final key in remote) {
      final saved = local
          .where((k) => k['keyVersion'] == key['keyVersion'])
          .singleOrNull;
      if (saved == null ||
          saved['signingPublicKey'] != key['signingPublicKey'] ||
          saved['encryptionPublicKey'] != key['encryptionPublicKey']) {
        throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
      }
      final before = DevicePublicKeyVersion.fromJson(saved);
      final after = DevicePublicKeyVersion.fromJson(key);
      if (!_transitionAllowed(before.status, after.status)) {
        // An unaccepted emergency may still show the old key active remotely.
        // Keep the local fail-closed revocation and retry the saved request.
        if (before.status == DeviceKeyStatus.revoked &&
            record['pendingRequest'] != null) {
          updated.add(saved);
          continue;
        }
        throw const KeyLifecycleException('KEY_VERSION_INVALID');
      }
      updated.add({...saved, ...after.toJson()});
    }
    // Keep a durably generated proposal that the server has not received yet.
    for (final saved in local) {
      if (!updated.any((k) => k['keyVersion'] == saved['keyVersion'])) {
        if (saved['status'] != 'PENDING') {
          throw const KeyLifecycleException('KEY_VERSION_INVALID');
        }
        updated.add(saved);
      }
    }
    if (!updated.any((k) => k['keyVersion'] == server['activeKeyVersion'])) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    record['keys'] = updated;
    record['activeKeyVersion'] = server['activeKeyVersion'];
    record['recoveryRequired'] = server['recoveryRequired'] == true;
    final request = record['pendingRequest'];
    if (request != null) {
      final proposal = _map(_map(request)['proposal']);
      final next = updated.singleWhere(
        (k) => k['keyVersion'] == proposal['nextKeyVersion'],
      );
      if (next['status'] != 'PENDING') record['pendingRequest'] = null;
      if (proposal['reason'] == 'EMERGENCY' && next['status'] == 'PENDING') {
        record['recoveryRequired'] = true;
      }
    }
    _expire(record);
    await _vault.write(record);
    return _state(record);
  }

  /// Initial trust must come from the explicit pairing comparison, never from
  /// a directory fetch. Subsequent replacements require dual continuity proofs.
  Future<void> pinComparedPeer({
    required String peerDeviceId,
    required DevicePublicKeyVersion key,
    required bool comparisonConfirmed,
  }) => _exclusive(() async {
    if (!comparisonConfirmed || key.keyVersion < 1) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    final record = await _record();
    final pins = _map(record['peerPins']);
    if (pins.containsKey(peerDeviceId)) {
      throw const KeyLifecycleException('KEY_ROTATION_CONFLICT');
    }
    KeyRotationCrypto.decode(key.signingPublicKey, 32);
    KeyRotationCrypto.decode(key.encryptionPublicKey, 32);
    pins[peerDeviceId] = {
      'keyVersion': key.keyVersion,
      'keys': {key.keyVersion.toString(): key.toJson()},
    };
    record['peerPins'] = pins;
    await _vault.write(record);
  });

  Future<void> acknowledgePeerRotation(
    String rotationId, {
    bool recoveryComparisonConfirmed = false,
  }) => _exclusive(() async {
    final record = await _record();
    final token = await _accessToken();
    final response = await _gateway.rotation(token, rotationId);
    final rotation = _map(response['rotation']);
    final proposal = _map(rotation['proposal']);
    if (!{'PENDING', 'ACTIVE', 'COMPLETED'}.contains(rotation['state'])) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    if (proposal['userId'] != userId ||
        proposal['deviceId'] == deviceId ||
        proposal['rotationId'] != rotationId) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    await _acceptPeerRotation(
      record,
      rotation,
      acknowledge: true,
      recoveryComparisonConfirmed: recoveryComparisonConfirmed,
    );
  });

  Future<void> _acceptPeerRotation(
    Map<String, Object?> record,
    Map<String, Object?> rotation, {
    required bool acknowledge,
    required bool recoveryComparisonConfirmed,
  }) async {
    final proposal = _map(rotation['proposal']);
    final pins = _map(record['peerPins']);
    final pin = _map(pins[proposal['deviceId']]);
    final versions = _map(pin['keys']);
    final old = _map(versions[proposal['previousKeyVersion'].toString()]);
    if (proposal['previousKeyVersion'] != pin['keyVersion'] &&
        proposal['nextKeyVersion'] != pin['keyVersion']) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    // Fully validate the untrusted transcript before any durable peer-pin
    // change. A revoked/failed/unknown rotation cannot poison local trust.
    final bytes = KeyRotationCrypto.proposalBytes(proposal);
    if (!await KeyRotationCrypto.verify(
          old['signingPublicKey']! as String,
          bytes,
          rotation['oldSignature']! as String,
        ) ||
        !await KeyRotationCrypto.verify(
          proposal['signingPublicKey']! as String,
          bytes,
          rotation['newSignature']! as String,
        )) {
      throw const KeyLifecycleException('KEY_CONTINUITY_INVALID');
    }
    if (proposal['reason'] == 'EMERGENCY' && !recoveryComparisonConfirmed) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    final existing = versions[proposal['nextKeyVersion'].toString()];
    if (existing != null &&
        (_map(existing)['signingPublicKey'] != proposal['signingPublicKey'] ||
            _map(existing)['encryptionPublicKey'] !=
                proposal['encryptionPublicKey'])) {
      throw const KeyLifecycleException('KEY_VERSION_INVALID');
    }
    final active = _keys(record)
        .where((k) => k['status'] == 'ACTIVE' && k['signingSeed'] != null)
        .singleOrNull;
    if (acknowledge && (active == null || record['recoveryRequired'] == true)) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    // Persist authenticated continuity before ack. Retrying is safe even when
    // the HTTP response is lost; neither path accepts an unsigned replacement.
    versions[proposal['nextKeyVersion'].toString()] = {
      if (existing != null) ..._map(existing),
      'keyVersion': proposal['nextKeyVersion'],
      'signingPublicKey': proposal['signingPublicKey'],
      'encryptionPublicKey': proposal['encryptionPublicKey'],
    };
    pin['keys'] = versions;
    pin['keyVersion'] = proposal['nextKeyVersion'];
    pins[proposal['deviceId']! as String] = pin;
    record['peerPins'] = pins;
    await _vault.write(record);
    if (acknowledge) {
      final version = active!['keyVersion']! as int;
      final signature = await KeyRotationCrypto.sign(
        KeyRotationCrypto.decode(active['signingSeed']! as String, 32),
        KeyRotationCrypto.acknowledgementBytes(
          proposal: proposal,
          peerDeviceId: deviceId,
          peerKeyVersion: version,
          trustConfirmed: recoveryComparisonConfirmed,
        ),
      );
      await _gateway.acknowledge(
        await _accessToken(),
        proposal['rotationId']! as String,
        {
          'peerKeyVersion': version,
          'nextKeyVersion': proposal['nextKeyVersion'],
          'trustConfirmed': recoveryComparisonConfirmed,
          'signature': signature,
        },
      );
    }
  }

  void _expire(Map<String, Object?> record) {
    final keys = _keys(record);
    for (final key in keys) {
      var view = DevicePublicKeyVersion.fromJson(key);
      if (view.status == DeviceKeyStatus.retiring &&
          !view.canVerifyAt(_clock())) {
        key['status'] = 'RETIRED';
        view = DevicePublicKeyVersion.fromJson(key);
      }
      if (view.status != DeviceKeyStatus.active &&
          view.status != DeviceKeyStatus.pending) {
        key.remove('signingSeed');
      }
      if (view.status == DeviceKeyStatus.retired ||
          view.status == DeviceKeyStatus.revoked) {
        key.remove('encryptionSeed');
      }
    }
    record['keys'] = keys;
  }

  DeviceKeyLifecycleState _state(Map<String, Object?> record) {
    final keys = _keys(record).map(DevicePublicKeyVersion.fromJson).toList();
    final active = keys
        .where((k) => k.status == DeviceKeyStatus.active)
        .singleOrNull;
    final request = record['pendingRequest'];
    return DeviceKeyLifecycleState(
      activeKeyVersion: record['activeKeyVersion']! as int,
      keys: List.unmodifiable(keys),
      recoveryRequired: record['recoveryRequired'] == true,
      rotationDueAt: active?.activatedAt?.add(const Duration(days: 90)),
      pendingRotationId: request == null
          ? null
          : _map(_map(request)['proposal'])['rotationId']! as String,
    );
  }

  Future<Map<String, Object?>> _record() async =>
      await _vault.read() ??
      (throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED'));

  static Map<String, Object?> _map(Object? value) {
    if (value is! Map) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    return Map<String, Object?>.from(value);
  }

  static List<Map<String, Object?>> _keys(Map<String, Object?> record) =>
      (record['keys']! as List).map(_map).toList();

  static bool _transitionAllowed(DeviceKeyStatus old, DeviceKeyStatus next) =>
      old == next ||
      next == DeviceKeyStatus.revoked ||
      (old == DeviceKeyStatus.pending &&
          {
            DeviceKeyStatus.active,
            DeviceKeyStatus.retiring,
            DeviceKeyStatus.retired,
          }.contains(next)) ||
      (old == DeviceKeyStatus.active &&
          {DeviceKeyStatus.retiring, DeviceKeyStatus.retired}.contains(next)) ||
      (old == DeviceKeyStatus.retiring && next == DeviceKeyStatus.retired);

  Future<T> _exclusive<T>(Future<T> Function() operation) {
    return _vault.exclusive(() async {
      try {
        return await operation();
      } on KeyLifecycleException catch (error, stack) {
        Error.throwWithStackTrace(error, stack);
      } catch (error, stack) {
        Error.throwWithStackTrace(
          const KeyLifecycleException('KEY_RESPONSE_INVALID'),
          stack,
        );
      }
    });
  }
}
