import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';

const tokens = AccountTokenSet(
  userId: 'u',
  deviceId: 's',
  accessToken: 'a',
  refreshToken: 'r',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = tokens;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async {
    value = tokens;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class _Account implements AccountSessionFacade {
  _Account(this.tokenStore)
    : backing = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: tokenStore,
      );
  @override
  final _Tokens tokenStore;
  final AccountSessionFacade backing;
  @override
  Stream<void> get sessionChanges => backing.sessionChanges;
  @override
  Future<AuthenticatedSessionFence?> captureAuthenticatedSession({
    required String userId,
    required String deviceId,
  }) => backing.captureAuthenticatedSession(userId: userId, deviceId: deviceId);
  @override
  Future<bool> authenticatedSessionCurrent(AuthenticatedSessionFence fence) =>
      backing.authenticatedSessionCurrent(fence);
  @override
  bool authenticatedSessionInMemoryCurrent(AuthenticatedSessionFence fence) =>
      backing.authenticatedSessionInMemoryCurrent(fence);
  bool active = true;
  bool switchSession = false;
  @override
  Future<AccountResult<List<AccountDevice>>> listDevices() async {
    if (switchSession) tokenStore.value = null;
    return AccountSuccess([
      AccountDevice(
        deviceId: 's',
        role: 'SOURCE',
        status: active ? 'ACTIVE' : 'REVOKED',
        displayName: '',
        createdAt: DateTime.utc(2026),
      ),
      AccountDevice(
        deviceId: 'm',
        role: 'MAIN',
        status: 'ACTIVE',
        displayName: '',
        createdAt: DateTime.utc(2026),
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Gateway implements AccountApiGateway {
  final refreshGate = Completer<Map<String, Object?>>();
  @override
  Future<Map<String, Object?>> refresh(String token) => refreshGate.future;
  @override
  Future<void> logout(String token) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Keys implements KeyLifecycleFacade {
  @override
  String get userId => 'u';
  @override
  String get deviceId => 's';
  bool trusted = true;
  @override
  Future<DevicePublicKeyVersion> trustedPeerKey(
    String peerDeviceId, {
    int? verificationVersion,
  }) async {
    if (!trusted) throw StateError('untrusted');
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

class _Permissions implements PermissionStatusFacade {
  PermissionState permission = PermissionState.granted;
  @override
  Future<Map<PermissionKind, PermissionState>> check(bool isMain) async => {
    PermissionKind.calls: permission,
    PermissionKind.sms: permission,
  };
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'production resolver requires explicit action and live role, trust, session and capability',
    () async {
      final store = _Tokens();
      final account = _Account(store);
      final keys = _Keys();
      final permissions = _Permissions();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          keyLifecycleFacadeProvider.overrideWith((ref) async => keys),
          permissionStatusFacadeProvider.overrideWithValue(permissions),
        ],
      );
      addTearDown(container.dispose);
      final service = container.read(sourcePurposeConsentServiceProvider)
        ..foreground(true);
      expect(service.granted(SourcePurpose.callObservation), false);
      keys.trusted = false;
      expect(await service.grant(SourcePurpose.callObservation), false);
      keys.trusted = true;
      account.active = false;
      expect(await service.grant(SourcePurpose.callObservation), false);
      account.active = true;
      permissions.permission = PermissionState.denied;
      expect(await service.grant(SourcePurpose.callObservation), false);
      permissions.permission = PermissionState.granted;
      account.switchSession = true;
      expect(await service.grant(SourcePurpose.callObservation), false);
      account.switchSession = false;
      store.value = tokens;
      expect(await service.grant(SourcePurpose.callObservation), true);
      final generation = service.leaseGeneration(
        SourcePurpose.callObservation,
      )!;
      keys.trusted = false;
      expect(
        await service.current(
          SourcePurpose.callObservation,
          leaseGeneration: generation,
        ),
        false,
      );
      expect(service.granted(SourcePurpose.callObservation), false);
    },
  );
  test(
    'same-token session ABA and refresh intent invalidate captured lease',
    () async {
      final store = _Tokens();
      final account = _Account(store);
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          keyLifecycleFacadeProvider.overrideWith((ref) async => _Keys()),
          permissionStatusFacadeProvider.overrideWithValue(_Permissions()),
        ],
      );
      addTearDown(container.dispose);
      final service = container.read(sourcePurposeConsentServiceProvider)
        ..foreground(true);
      expect(await service.grant(SourcePurpose.smsObservation), true);
      final old = service.capture(SourcePurpose.smsObservation)!;
      var notifications = 0;
      final changes = service.changes.listen((_) => notifications++);
      addTearDown(changes.cancel);
      await account.backing.logout();
      store.value = tokens;
      expect(service.granted(SourcePurpose.smsObservation), false);
      expect(notifications, greaterThan(0));
      expect(service.capturedInMemoryCurrent(old), false);
      expect(
        await service.capturedCurrent(
          old,
          purpose: old.purpose,
          user: old.user,
          source: old.source,
          main: old.main,
        ),
        false,
      );
      expect(await service.grant(SourcePurpose.smsObservation), true);
      final refreshed = service.capture(SourcePurpose.smsObservation)!;
      final pending = account.backing.refresh();
      expect(service.granted(SourcePurpose.smsObservation), false);
      expect(service.capturedInMemoryCurrent(refreshed), false);
      (account.backing.gateway as _Gateway).refreshGate.complete({
        'userId': 'u',
        'deviceId': 's',
        'accessToken': 'a',
        'refreshToken': 'r',
      });
      await pending;
      expect(service.granted(SourcePurpose.smsObservation), false);
      expect(service.capturedInMemoryCurrent(refreshed), false);
    },
  );
}
