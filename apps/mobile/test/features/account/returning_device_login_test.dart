import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/account/base/secure_account_token_store.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_device_association_store.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/device_enrollment_facade.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';

void main() {
  for (final role in EnrollmentRole.values) {
    test(
      '$role enrollment survives logout and sends device on login',
      () async {
        final storage = _Storage();
        final gateway = _Gateway();
        final account = _account(gateway, storage);
        final first = await account.login(_credentials);
        final challenge =
            ((first as AccountSuccess<LoginOutcome>).value
                    as EnrollmentRequiredLogin)
                .challenge;
        final enrollment = DeviceEnrollmentFacade(
          account,
          vaultFor: (tokens) => DeviceKeyVault(
            userId: tokens.userId,
            deviceId: tokens.deviceId,
            storage: storage,
          ),
        );
        expect(
          await enrollment.enroll(
            challenge: challenge,
            role: role,
            platform: 'android',
            appVersion: '1',
            displayName: 'Phone',
          ),
          isA<AccountSuccess<void>>(),
        );
        expect(gateway.role, role.name.toUpperCase());
        await account.logout();
        // A fresh facade demonstrates persistence across app restarts.
        final returning = _account(gateway, storage);
        final result = await returning.login(_credentials);
        expect(gateway.requests.last['deviceId'], 'device-1');
        expect(result, isA<AccountSuccess<LoginOutcome>>());
        expect(
          (result as AccountSuccess<LoginOutcome>).value,
          isA<AuthenticatedLogin>(),
        );
      },
    );
  }

  test(
    'different account, failed login, and revoked device are isolated',
    () async {
      final storage = _Storage();
      final gateway = _Gateway();
      final account = _account(gateway, storage);
      await SecureAccountDeviceAssociationStore(storage: storage).write(
        const AccountDeviceAssociation('a@example.com', 'user-1', 'device-1'),
      );
      gateway.error = const AccountApiException('AUTH_INVALID_CREDENTIALS');
      await account.login(_credentials);
      expect(gateway.requests.last['deviceId'], 'device-1');
      gateway.error = null;
      await account.login(
        const AccountCredentials(email: 'other@example.com', password: 'pass'),
      );
      expect(gateway.requests.last.containsKey('deviceId'), isFalse);
      gateway.error = const AccountApiException('DEVICE_REVOKED');
      final revoked = await account.login(_credentials);
      expect(
        (revoked as AccountFailureResult<LoginOutcome>).failure.code,
        AccountFailureCode.deviceRevoked,
      );
      expect(gateway.requests.last['deviceId'], 'device-1');
      expect(
        (await SecureAccountDeviceAssociationStore(
          storage: storage,
        ).read())?.deviceId,
        'device-1',
      );
    },
  );

  test('stale login cannot store a device association', () async {
    final storage = _Storage();
    final gateway = _Gateway()..pending = Completer();
    final account = _account(gateway, storage);
    final pending = account.login(_credentials, deviceId: 'device-1');
    await Future<void>.delayed(Duration.zero);
    await account.logout();
    gateway.pending!.complete(_Gateway.tokens);
    expect(await pending, isA<AccountFailureResult<LoginOutcome>>());
    expect(
      await SecureAccountDeviceAssociationStore(storage: storage).read(),
      isNull,
    );
  });

  test('failed vault installation never records an association', () async {
    final storage = _Storage()..failVaultWrites = true;
    final gateway = _Gateway();
    final account = _account(gateway, storage);
    final login = await account.login(_credentials);
    final challenge =
        ((login as AccountSuccess<LoginOutcome>).value
                as EnrollmentRequiredLogin)
            .challenge;
    final result =
        await DeviceEnrollmentFacade(
          account,
          vaultFor: (tokens) => DeviceKeyVault(
            userId: tokens.userId,
            deviceId: tokens.deviceId,
            storage: storage,
          ),
        ).enroll(
          challenge: challenge,
          role: EnrollmentRole.main,
          platform: 'android',
          appVersion: '1',
          displayName: 'Phone',
        );
    expect(result, isA<AccountFailureResult<void>>());
    expect(
      await SecureAccountDeviceAssociationStore(storage: storage).read(),
      isNull,
    );
    expect(await SecureAccountTokenStore(storage: storage).read(), isNull);
  });

  test('known device cannot silently turn into enrollment', () async {
    final storage = _Storage();
    await SecureAccountDeviceAssociationStore(storage: storage).write(
      const AccountDeviceAssociation('a@example.com', 'user-1', 'device-1'),
    );
    final gateway = _Gateway()..forceEnrollment = true;
    final result = await _account(gateway, storage).login(_credentials);
    expect(
      (result as AccountFailureResult<LoginOutcome>).failure.code,
      AccountFailureCode.deviceRevoked,
    );
  });
}

const _credentials = AccountCredentials(
  email: 'a@example.com',
  password: 'pass',
);

AccountSessionFacade _account(_Gateway gateway, _Storage storage) =>
    AccountSessionFacade(
      gateway: gateway,
      tokenStore: SecureAccountTokenStore(storage: storage),
      associationStore: SecureAccountDeviceAssociationStore(storage: storage),
    );

class _Storage implements SecureKeyValueStore {
  final values = <String, String>{};
  bool failVaultWrites = false;
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (failVaultWrites && key.startsWith('device_key_lifecycle_')) {
      throw StateError('vault unavailable');
    }
    values[key] = value;
  }
}

class _Gateway implements AccountApiGateway {
  final requests = <Map<String, Object?>>[];
  AccountApiException? error;
  Completer<Map<String, Object?>>? pending;
  bool forceEnrollment = false;
  String? role;
  static const tokens = <String, Object?>{
    'tokens': {
      'accessToken': 'access',
      'refreshToken': 'refresh',
      'userId': 'user-1',
      'deviceId': 'device-1',
    },
  };
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async {
    requests.add(request);
    if (error != null) throw error!;
    if (pending != null) return pending!.future;
    if (!request.containsKey('deviceId') || forceEnrollment) {
      return {
        'enrollment': {
          'enrollmentToken': 'enrollment',
          'enrollmentChallenge': 'challenge',
        },
      };
    }
    return tokens;
  }

  @override
  Future<Map<String, Object?>> enroll(Map<String, Object?> request) async {
    role = request['role'] as String;
    return Map<String, Object?>.from(tokens['tokens']! as Map);
  }

  @override
  Future<void> logout(String accessToken) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
