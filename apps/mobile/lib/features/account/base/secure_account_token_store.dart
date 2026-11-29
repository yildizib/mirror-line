import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_device_association_store.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';

/// Stores only opaque server-issued tokens. Never log values from this store.
class SecureAccountTokenStore implements AccountTokenStore {
  SecureAccountTokenStore({SecureKeyValueStore? storage})
    : _storage =
          storage ??
          FlutterSecureKeyValueStore(
            const FlutterSecureStorage(aOptions: AndroidOptions()),
          );

  static const _sessionRecordKey = 'account_session_record_v1';
  final SecureKeyValueStore _storage;

  @override
  Future<AccountTokenSet?> read() async {
    final record = await _storage.read(_sessionRecordKey);
    if (record == null) return null;
    try {
      final value = jsonDecode(record);
      if (value is! Map<String, dynamic> || value['version'] != 1) {
        await clear();
        return null;
      }
      final accessToken = value['accessToken'];
      final refreshToken = value['refreshToken'];
      final userId = value['userId'];
      final deviceId = value['deviceId'];
      if (accessToken is! String ||
          refreshToken is! String ||
          userId is! String ||
          deviceId is! String) {
        await clear();
        return null;
      }
      return AccountTokenSet(
        accessToken: accessToken,
        refreshToken: refreshToken,
        userId: userId,
        deviceId: deviceId,
      );
    } catch (_) {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(AccountTokenSet tokens) async {
    await _storage.write(
      _sessionRecordKey,
      jsonEncode({
        'version': 1,
        'accessToken': tokens.accessToken,
        'refreshToken': tokens.refreshToken,
        'userId': tokens.userId,
        'deviceId': tokens.deviceId,
      }),
    );
  }

  @override
  Future<void> clear() async {
    await _storage.delete(_sessionRecordKey);
  }
}

/// Stored separately from session credentials and retained on logout.
class SecureAccountDeviceAssociationStore
    implements AccountDeviceAssociationStore {
  SecureAccountDeviceAssociationStore({SecureKeyValueStore? storage})
    : _storage =
          storage ??
          FlutterSecureKeyValueStore(
            const FlutterSecureStorage(aOptions: AndroidOptions()),
          );

  static const _key = 'account_device_association_v1';
  final SecureKeyValueStore _storage;

  @override
  Future<void> clear() => _storage.delete(_key);

  @override
  Future<AccountDeviceAssociation?> read() async {
    final record = await _storage.read(_key);
    if (record == null) return null;
    try {
      final value = jsonDecode(record);
      if (value is Map &&
          value['version'] == 1 &&
          value['email'] is String &&
          value['userId'] is String &&
          value['deviceId'] is String &&
          (value['email'] as String).isNotEmpty &&
          (value['userId'] as String).isNotEmpty &&
          (value['deviceId'] as String).isNotEmpty) {
        return AccountDeviceAssociation(
          value['email'] as String,
          value['userId'] as String,
          value['deviceId'] as String,
        );
      }
    } on FormatException {
      // Invalid records cannot be used as device identity.
    }
    return null;
  }

  @override
  Future<void> write(AccountDeviceAssociation association) => _storage.write(
    _key,
    jsonEncode({
      'version': 1,
      'email': association.email,
      'userId': association.userId,
      'deviceId': association.deviceId,
    }),
  );
}
