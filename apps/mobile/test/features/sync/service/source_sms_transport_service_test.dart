import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/sync/base/source_sms_transport_store.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/source_sms_transport_facade.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Mutable fake for storage failures and race injection.
// ignore: must_be_immutable
class _Preferences implements SharedPreferencesAsync {
  final values = <String, String>{};
  bool failRead = false, failWrite = false;
  void Function()? afterWrite, afterRead;
  @override
  Future<String?> getString(String key) async {
    if (failRead) throw StateError('read failed');
    final value = values[key];
    afterRead?.call();
    return value;
  }

  @override
  Future<void> setString(String key, String value) async {
    if (failWrite) throw StateError('write failed');
    values[key] = value;
    afterWrite?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = token('u', 's');
  static AccountTokenSet token(String user, String device) => AccountTokenSet(
    userId: user,
    deviceId: device,
    accessToken: 'a',
    refreshToken: 'r',
  );
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class _Gateway implements AccountApiGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
  final changes = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get sessionChanges => changes.stream;
  bool active = true, failList = false;
  String role = 'SOURCE';
  @override
  Future<AuthenticatedSessionFence?> captureAuthenticatedSession({
    required String userId,
    required String deviceId,
  }) => backing.captureAuthenticatedSession(userId: userId, deviceId: deviceId);
  @override
  Future<bool> authenticatedSessionCurrent(AuthenticatedSessionFence fence) =>
      backing.authenticatedSessionCurrent(fence);
  @override
  Future<AccountResult<List<AccountDevice>>> listDevices() async {
    if (failList) throw StateError('role lookup failed');
    return AccountSuccess([
      AccountDevice(
        deviceId: tokenStore.value?.deviceId ?? '',
        role: role,
        status: active ? 'ACTIVE' : 'REVOKED',
        displayName: '',
        createdAt: DateTime.utc(2026),
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelayedFacade implements SourceSmsTransportFacade {
  final changes = StreamController<void>.broadcast(sync: true);
  final pending = Completer<void>();
  @override
  Stream<void> get sessionChanges => changes.stream;
  @override
  Future<void> select(SourceSmsTransport transport) => pending.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'selection is scoped and fails closed on storage or session failure',
    () async {
      final preferences = _Preferences();
      final tokens = _Tokens();
      final account = _Account(tokens);
      addTearDown(account.backing.dispose);
      addTearDown(account.changes.close);
      final store = SourceSmsTransportStore(preferences: preferences);
      final service = SourceSmsTransportService(
        SourceSmsTransportFacade(account: account, store: store),
      );
      expect(await service.read(), SourceSmsTransport.legacy);
      var changes = 0;
      final subscription = service.sessionChanges.listen((_) => changes++);
      addTearDown(subscription.cancel);
      account.changes.add(null);
      expect(changes, 1);
      await service.select(SourceSmsTransport.server);
      expect(await service.read(), SourceSmsTransport.server);
      tokens.value = _Tokens.token('u', 'other');
      expect(await service.read(), SourceSmsTransport.legacy);
      tokens.value = _Tokens.token('other-user', 's');
      expect(await service.read(), SourceSmsTransport.legacy);
      tokens.value = _Tokens.token('u', 's');
      expect(await service.read(), SourceSmsTransport.server);
      preferences.afterRead = () => tokens.value = null;
      await expectLater(service.read(), throwsStateError);
      preferences.afterRead = null;
      tokens.value = _Tokens.token('u', 's');
      preferences.failRead = true;
      await expectLater(service.read(), throwsStateError);
      preferences.failRead = false;
      preferences.failWrite = true;
      await expectLater(
        service.select(SourceSmsTransport.legacy),
        throwsStateError,
      );
      preferences.failWrite = false;
      expect(await service.read(), SourceSmsTransport.server);
      account.active = false;
      await expectLater(service.read(), throwsStateError);
      account.active = true;
      account.role = 'MAIN';
      await expectLater(service.read(), throwsStateError);
      account.role = 'SOURCE';
      account.failList = true;
      await expectLater(service.read(), throwsStateError);
      account.failList = false;
      preferences.afterWrite = () => tokens.value = null;
      await expectLater(
        service.select(SourceSmsTransport.legacy),
        throwsStateError,
      );
      preferences.afterWrite = null;
      tokens.value = _Tokens.token('u', 's');
      expect(await service.read(), SourceSmsTransport.legacy);
      await store.write('u', 's', 'invalid');
      await expectLater(service.read(), throwsStateError);
    },
  );
  test(
    'overlapping selections fail closed until first write finishes',
    () async {
      final facade = _DelayedFacade();
      final service = SourceSmsTransportService(facade);
      addTearDown(() async {
        service.dispose();
        await facade.changes.close();
      });
      final old = service.generation;
      final pending = service.select(SourceSmsTransport.server);
      expect(service.isChanging, isTrue);
      expect(service.current(old), isFalse);
      await expectLater(
        service.select(SourceSmsTransport.legacy),
        throwsStateError,
      );
      expect(service.isChanging, isTrue);
      facade.pending.complete();
      await pending;
      expect(service.isChanging, isFalse);
      expect(service.current(old), isFalse);
    },
  );
}
