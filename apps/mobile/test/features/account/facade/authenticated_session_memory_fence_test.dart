import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';

const original = AccountTokenSet(
  userId: 'u',
  deviceId: 'd',
  accessToken: 'a',
  refreshToken: 'r',
);

class _Store implements AccountTokenStore {
  AccountTokenSet? value = original;
  int reads = 0;
  Completer<void>? clearStarted, clearGate;
  @override
  Future<AccountTokenSet?> read() async {
    reads++;
    return value;
  }

  @override
  Future<void> write(AccountTokenSet token) async {
    value = token;
  }

  @override
  Future<void> clear() async {
    clearStarted?.complete();
    await clearGate?.future;
    value = null;
  }
}

class _Gateway implements AccountApiGateway {
  Completer<void>? refreshStarted, refreshGate;
  @override
  Future<Map<String, Object?>> refresh(String token) async {
    refreshStarted?.complete();
    await refreshGate?.future;
    return {
      'accessToken': 'new',
      'refreshToken': 'new-r',
      'userId': 'u',
      'deviceId': 'd',
    };
  }

  @override
  Future<void> logout(String token) async {}
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async => {
    'tokens': {
      'accessToken': 'a',
      'refreshToken': 'r',
      'userId': 'u',
      'deviceId': 'd',
    },
  };
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'session events fire synchronously at refresh and account switch intent',
    () async {
      final gateway = _Gateway()..refreshGate = Completer<void>();
      final account = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _Store(),
      );
      addTearDown(account.dispose);
      var events = 0;
      final subscription = account.sessionChanges.listen((_) => events++);
      addTearDown(subscription.cancel);
      final refresh = account.refresh();
      expect(events, 1);
      gateway.refreshGate!.complete();
      await refresh;
      final beforeLogin = events;
      final login = account.login(
        const AccountCredentials(email: 'x@example.com', password: 'password'),
      );
      expect(events, greaterThan(beforeLogin));
      await login;
      final beforeLogout = events;
      final logout = account.logout();
      expect(events, greaterThan(beforeLogout));
      await logout;
    },
  );

  test('synchronous refresh listener cannot capture a session', () async {
    final gateway = _Gateway()..refreshGate = Completer<void>();
    final account = AccountSessionFacade(
      gateway: gateway,
      tokenStore: _Store(),
    );
    addTearDown(account.dispose);
    Future<AuthenticatedSessionFence?>? captured;
    final subscription = account.sessionChanges.listen((_) {
      captured ??= account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'd',
      );
    });
    addTearDown(subscription.cancel);
    final refresh = account.refresh();
    expect(await captured, isNull);
    gateway.refreshGate!.complete();
    await refresh;
  });

  test('synchronous mutation listener cannot capture a session', () async {
    final store = _Store()..clearGate = Completer<void>();
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: store,
    );
    addTearDown(account.dispose);
    Future<AuthenticatedSessionFence?>? captured;
    final subscription = account.sessionChanges.listen((_) {
      captured ??= account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'd',
      );
    });
    addTearDown(subscription.cancel);
    final clearing = account.clearLocalSessionIfCurrent(original);
    expect(await captured, isNull);
    store.clearGate!.complete();
    await clearing;
  });

  test(
    'sync check has no IO and rejects other facade and logout ABA',
    () async {
      final store = _Store();
      final gateway = _Gateway();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final other = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final fence = (await account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'd',
      ))!;
      final reads = store.reads;
      expect(account.authenticatedSessionInMemoryCurrent(fence), true);
      expect(other.authenticatedSessionInMemoryCurrent(fence), false);
      expect(store.reads, reads);
      final logout = account.logout();
      expect(account.authenticatedSessionInMemoryCurrent(fence), false);
      await logout;
      await account.login(
        const AccountCredentials(email: 'x@example.com', password: 'password'),
      );
      expect(account.authenticatedSessionInMemoryCurrent(fence), false);
    },
  );
  test(
    'refresh intent invalidates before response and blocks new capture',
    () async {
      final store = _Store();
      final gateway = _Gateway()
        ..refreshStarted = Completer<void>()
        ..refreshGate = Completer<void>();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final fence = (await account.captureAuthenticatedSession(
        userId: 'u',
        deviceId: 'd',
      ))!;
      final refresh = account.refresh();
      expect(account.authenticatedSessionInMemoryCurrent(fence), false);
      await gateway.refreshStarted!.future;
      expect(
        await account.captureAuthenticatedSession(userId: 'u', deviceId: 'd'),
        isNull,
      );
      gateway.refreshGate!.complete();
      await refresh;
      expect(account.authenticatedSessionInMemoryCurrent(fence), false);
      expect(
        await account.captureAuthenticatedSession(userId: 'u', deviceId: 'd'),
        isNotNull,
      );
    },
  );
  test('clear intent fences before delayed token mutation', () async {
    final store = _Store()
      ..clearStarted = Completer<void>()
      ..clearGate = Completer<void>();
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: store,
    );
    final fence = (await account.captureAuthenticatedSession(
      userId: 'u',
      deviceId: 'd',
    ))!;
    final clearing = account.clearLocalSessionIfCurrent(original);
    expect(account.authenticatedSessionInMemoryCurrent(fence), false);
    await store.clearStarted!.future;
    expect(account.authenticatedSessionInMemoryCurrent(fence), false);
    store.clearGate!.complete();
    await clearing;
    expect(
      await account.captureAuthenticatedSession(userId: 'u', deviceId: 'd'),
      isNull,
    );
  });
}
