import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/account/base/secure_account_token_store.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';

class _Storage implements SecureKeyValueStore {
  final values = <String, String>{};
  final deleted = <String>[];
  Object? readFailure;
  Object? writeFailure;
  Object? deleteFailure;

  @override
  Future<void> delete(String key) async {
    if (deleteFailure != null) throw deleteFailure!;
    deleted.add(key);
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async {
    if (readFailure != null) throw readFailure!;
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (writeFailure != null) throw writeFailure!;
    values[key] = value;
  }
}

void main() {
  const tokens = AccountTokenSet(
    accessToken: 'opaque-access',
    refreshToken: 'opaque-refresh',
    userId: 'user-1',
    deviceId: 'device-1',
  );

  test('writes opaque versioned tokens and reads the same session', () async {
    final storage = _Storage();
    final store = SecureAccountTokenStore(storage: storage);

    await store.write(tokens);
    final record =
        jsonDecode(storage.values.values.single) as Map<String, dynamic>;
    expect(record['version'], 1);
    expect(record['accessToken'], 'opaque-access');

    final restored = await store.read();
    expect(restored!.refreshToken, tokens.refreshToken);
    expect(restored.userId, tokens.userId);
    await store.clear();
    expect(storage.values, isEmpty);
  });

  test(
    'rejects and clears malformed, unsupported, or incomplete records',
    () async {
      for (final record in [
        'not json',
        jsonEncode({'version': 2}),
        jsonEncode({'version': 1}),
        jsonEncode({
          'version': 1,
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
        }),
        jsonEncode({
          'version': 1,
          'accessToken': 1,
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        }),
      ]) {
        final storage = _Storage()
          ..values['account_session_record_v1'] = record;

        expect(await SecureAccountTokenStore(storage: storage).read(), isNull);
        expect(storage.values, isEmpty);
        expect(storage.deleted, ['account_session_record_v1']);
      }
    },
  );

  test(
    'storage operation failures propagate without treating data as valid',
    () async {
      final storage = _Storage()..readFailure = StateError('unavailable');
      final store = SecureAccountTokenStore(storage: storage);
      await expectLater(store.read(), throwsStateError);

      storage
        ..readFailure = null
        ..writeFailure = StateError('locked');
      await expectLater(store.write(tokens), throwsStateError);

      storage
        ..writeFailure = null
        ..deleteFailure = StateError('locked');
      await expectLater(store.clear(), throwsStateError);
    },
  );

  test(
    'default secure-storage adapter performs the same opaque lifecycle',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = SecureAccountTokenStore();

      await store.write(tokens);
      expect((await store.read())!.deviceId, 'device-1');
      await store.clear();
      expect(await store.read(), isNull);
    },
  );
}
