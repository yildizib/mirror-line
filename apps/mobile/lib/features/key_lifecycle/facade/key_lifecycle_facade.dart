import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_gateway.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_schedule.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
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
    if (active == null) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
    final version = active['keyVersion']! as int;
    final signature = await KeyRotationCrypto.sign(
      KeyRotationCrypto.decode(active['signingSeed']! as String, 32),
      KeyRotationCrypto.acknowledgementBytes(
        proposal: proposal,
        peerDeviceId: deviceId,
        peerKeyVersion: version,
        trustConfirmed: recoveryComparisonConfirmed,
      ),
    );
    // Persist authenticated continuity before ack. Retrying is safe even when
    // the HTTP response is lost; neither path accepts an unsigned replacement.
    versions[proposal['nextKeyVersion'].toString()] = {
      'keyVersion': proposal['nextKeyVersion'],
      'signingPublicKey': proposal['signingPublicKey'],
      'encryptionPublicKey': proposal['encryptionPublicKey'],
    };
    pin['keys'] = versions;
    pin['keyVersion'] = proposal['nextKeyVersion'];
    pins[proposal['deviceId']! as String] = pin;
    record['peerPins'] = pins;
    await _vault.write(record);
    await _gateway.acknowledge(token, rotationId, {
      'peerKeyVersion': version,
      'nextKeyVersion': proposal['nextKeyVersion'],
      'trustConfirmed': recoveryComparisonConfirmed,
      'signature': signature,
    });
  });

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
