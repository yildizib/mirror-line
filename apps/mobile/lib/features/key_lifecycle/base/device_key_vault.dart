import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mirrorline/core/security/platform_secure_storage.dart';
import 'package:mirrorline/core/security/secure_account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';

/// One atomic, device-local secure-storage record per canonical identity.
/// Private fields never leave this base layer through public state or HTTP.
class DeviceKeyVault {
  DeviceKeyVault({
    required String userId,
    required String deviceId,
    AccountSecureKeyValueStore? storage,
  }) : _key = 'device_key_lifecycle_v1_${userId}_$deviceId',
       _storage = storage ?? _PlatformKeyStorage();

  final String _key;
  final AccountSecureKeyValueStore _storage;
  static final _operations = <String, Future<void>>{};

  /// Serialize all facades for this identity in the application isolate.
  Future<T> exclusive<T>(Future<T> Function() operation) {
    final result = Completer<T>();
    final next = (_operations[_key] ?? Future<void>.value()).then((_) async {
      try {
        result.complete(await operation());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    _operations[_key] = next;
    unawaited(
      next.whenComplete(() {
        if (identical(_operations[_key], next)) _operations.remove(_key);
      }),
    );
    return result.future;
  }

  Future<Map<String, Object?>?> read() async {
    final raw = await _storage.read(_key);
    if (raw == null) return null;
    try {
      return Map<String, Object?>.from(jsonDecode(raw) as Map);
    } catch (_) {
      throw const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    }
  }

  Future<void> write(Map<String, Object?> record) =>
      _storage.write(_key, jsonEncode(record));

  /// Called by device enrollment composition with locally generated keypairs.
  /// It never replaces an existing identity or silently generates replacement keys.
  Future<void> installRegisteredKeys({
    required SimpleKeyPair signing,
    required SimpleKeyPair encryption,
    required DateTime activatedAt,
  }) => exclusive(() async {
    if (await read() != null) {
      throw const KeyLifecycleException('KEY_ROTATION_CONFLICT');
    }
    await write({
      'activeKeyVersion': 1,
      'recoveryRequired': false,
      'keys': [
        await keyRecord(
          1,
          signing,
          encryption,
          DeviceKeyStatus.active,
          activatedAt: activatedAt,
        ),
      ],
      'pendingRequest': null,
      'peerPins': <String, Object?>{},
    });
  });

  static Future<Map<String, Object?>> generatePending(int version) async =>
      keyRecord(
        version,
        await Ed25519().newKeyPair(),
        await X25519().newKeyPair(),
        DeviceKeyStatus.pending,
      );

  static Future<Map<String, Object?>> keyRecord(
    int version,
    SimpleKeyPair signing,
    SimpleKeyPair encryption,
    DeviceKeyStatus status, {
    DateTime? activatedAt,
  }) async => {
    ...DevicePublicKeyVersion(
      keyVersion: version,
      status: status,
      signingPublicKey: KeyRotationCrypto.encode(
        (await signing.extractPublicKey()).bytes,
      ),
      encryptionPublicKey: KeyRotationCrypto.encode(
        (await encryption.extractPublicKey()).bytes,
      ),
      activatedAt: activatedAt,
    ).toJson(),
    'signingSeed': KeyRotationCrypto.encode(
      await signing.extractPrivateKeyBytes(),
    ),
    'encryptionSeed': KeyRotationCrypto.encode(
      await encryption.extractPrivateKeyBytes(),
    ),
  };
}

class _PlatformKeyStorage implements AccountSecureKeyValueStore {
  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
    mOptions: macOsKeychainOptions,
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
      synchronizable: false,
    ),
  );
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
