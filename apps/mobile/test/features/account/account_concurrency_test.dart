import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';

void main() {
  const first = AccountTokenSet(
    accessToken: 'first-access',
    refreshToken: 'first-refresh',
    userId: 'first',
    deviceId: 'first-device',
  );
  const second = AccountTokenSet(
    accessToken: 'second-access',
    refreshToken: 'second-refresh',
    userId: 'second',
    deviceId: 'second-device',
  );

  AccountSessionFacade facade(_Gateway gateway, _Store store) =>
      AccountSessionFacade(gateway: gateway, tokenStore: store);

  test('confirmed logout reports local and remote outcomes', () async {
    final store = _Store(first);
    final gateway = _Gateway();
    final subject = facade(gateway, store);
    expect(await subject.confirmLogout(), SignOutOutcome.signedOut);
    expect(store.value, isNull);
    expect(await subject.confirmLogout(), SignOutOutcome.signedOut);

    store.value = first;
    store.clearError = StateError('unavailable');
    expect(await subject.confirmLogout(), SignOutOutcome.localClearFailed);
    expect(store.value, same(first));
    store.clearError = null;
    gateway.logoutError = StateError('offline');
    expect(await subject.confirmLogout(), SignOutOutcome.remoteUnconfirmed);
    expect(store.value, isNull);
    expect(await subject.confirmLogout(), SignOutOutcome.remoteUnconfirmed);
  });

  test('late confirmed logout is superseded by same-device login', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..logoutGate = Completer<void>()
      ..loginResponses.add({
        'tokens': {
          ..._flat(first),
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
        },
      });
    final subject = facade(gateway, store);
    final pending = subject.confirmLogout();
    await gateway.logoutStarted.future;
    await subject.login(_credentials);
    gateway.logoutGate!.complete();
    expect(await pending, SignOutOutcome.superseded);
    expect(store.value?.accessToken, 'new-access');
  });

  test('duplicate confirmed logouts share a delayed read', () async {
    final readGate = Completer<AccountTokenSet?>();
    final store = _Store(first)..readGates = [readGate];
    final gateway = _Gateway();
    final subject = facade(gateway, store);
    final old = subject.confirmLogout();
    await store.readStarted.future;
    final current = subject.confirmLogout();
    readGate.complete(first);
    expect(await old, SignOutOutcome.signedOut);
    expect(await current, SignOutOutcome.signedOut);
    expect(store.value, isNull);
  });

  test('duplicate logout shares delayed clear and remote revocation', () async {
    final store = _Store(first)..clearGate = Completer<void>();
    final gateway = _Gateway()..logoutGate = Completer<void>();
    final subject = facade(gateway, store);
    final firstCall = subject.confirmLogout();
    await store.clearStarted.future;
    final duringClear = subject.confirmLogout();
    store.clearGate!.complete();
    await gateway.logoutStarted.future;
    final duringRemote = subject.confirmLogout();
    gateway.logoutGate!.complete();
    expect(
      await Future.wait([firstCall, duringClear, duringRemote]),
      everyElement(SignOutOutcome.signedOut),
    );
    expect(gateway.calls, 1);
  });

  test('new login and logout do not join an old delayed revocation', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..logoutGate = Completer<void>()
      ..loginResponses.add(_tokens(second));
    final subject = facade(gateway, store);
    final old = subject.confirmLogout();
    await gateway.logoutStarted.future;
    await subject.login(_credentials);
    final current = subject.confirmLogout();
    gateway.logoutGate!.complete();
    expect(await old, SignOutOutcome.superseded);
    expect(await current, SignOutOutcome.signedOut);
    expect(gateway.calls, 3);
    expect(store.value, isNull);
  });

  test(
    'new login during delayed clear keeps new tokens and revokes old',
    () async {
      final store = _Store(first)..clearGate = Completer<void>();
      final gateway = _Gateway()..loginResponses.add(_tokens(second));
      final subject = facade(gateway, store);
      final old = subject.confirmLogout();
      await store.clearStarted.future;
      final login = subject.login(_credentials);
      store.clearGate!.complete();
      await login;
      expect(await old, SignOutOutcome.superseded);
      expect(store.value?.accessToken, second.accessToken);
      expect(gateway.logoutBearer, first.accessToken);
    },
  );

  test('partial storage removal cannot become confirmed on retry', () async {
    final store = _Store(first)..partialClearError = true;
    final subject = facade(_Gateway(), store);
    expect(await subject.confirmLogout(), SignOutOutcome.localClearFailed);
    expect(store.value, isNull);
    store.partialClearError = false;
    expect(await subject.confirmLogout(), SignOutOutcome.remoteUnconfirmed);
  });

  test('a successful new login starts a fresh sign-out lineage', () async {
    final store = _Store(first);
    final gateway = _Gateway()..logoutError = StateError('offline');
    final subject = facade(gateway, store);
    expect(await subject.confirmLogout(), SignOutOutcome.remoteUnconfirmed);
    expect(await subject.confirmLogout(), SignOutOutcome.remoteUnconfirmed);
    gateway.logoutError = null;
    gateway.loginResponses.add(_tokens(second));
    await subject.login(_credentials);
    expect(await subject.confirmLogout(), SignOutOutcome.signedOut);
  });

  test('stale remote failure cannot contaminate a newer sign-out', () async {
    final store = _Store(first);
    final oldRemote = Completer<void>();
    final gateway = _Gateway()
      ..logoutGate = oldRemote
      ..loginResponses.add(_tokens(second));
    final subject = facade(gateway, store);
    final old = subject.confirmLogout();
    await gateway.logoutStarted.future;
    await subject.login(_credentials);
    gateway.logoutGate = null;
    expect(await subject.confirmLogout(), SignOutOutcome.signedOut);
    oldRemote.completeError(StateError('offline'));
    expect(await old, SignOutOutcome.superseded);
    expect(await subject.confirmLogout(), SignOutOutcome.signedOut);
  });

  test(
    'login write delayed then logout leaves no resurrected tokens',
    () async {
      final store = _Store()..writeGate = Completer<void>();
      final gateway = _Gateway()..loginResponses.add(_tokens(first));
      final subject = facade(gateway, store);

      final login = subject.login(_credentials);
      await store.writeStarted.future;
      final logout = subject.logout();
      store.writeGate!.complete();
      await logout;

      expect(
        await login,
        isA<AccountFailureResult<LoginOutcome>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.sessionExpired,
        ),
      );
      expect(store.value, isNull);
    },
  );

  test('logout clear delayed then newer login persists', () async {
    final store = _Store(first)..clearGate = Completer<void>();
    final gateway = _Gateway()..loginResponses.add(_tokens(second));
    final subject = facade(gateway, store);

    final logout = subject.logout();
    await store.clearStarted.future;
    final login = subject.login(_credentials);
    store.clearGate!.complete();
    await logout;
    await login;

    expect(store.value?.userId, 'second');
  });

  test('old logout HTTP completion cannot clear newer login', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..logoutGate = Completer<void>()
      ..loginResponses.add(_tokens(second));
    final subject = facade(gateway, store);

    final logout = subject.logout();
    await gateway.logoutStarted.future;
    final login = subject.login(_credentials);
    await login;
    gateway.logoutGate!.complete();
    await logout;

    expect(store.value?.userId, 'second');
    expect(gateway.logoutBearer, 'first-access');
  });

  test('feature session cleanup shares the lock with a newer login', () async {
    final store = _Store(first)..clearGate = Completer<void>();
    final gateway = _Gateway()..loginResponses.add(_tokens(second));
    final subject = facade(gateway, store);
    final cleanup = subject.clearLocalSessionIfCurrent(first);
    await store.clearStarted.future;
    final login = subject.login(_credentials);
    store.clearGate!.complete();
    await cleanup;
    await login;
    expect(store.value?.userId, second.userId);

    await subject.clearLocalSessionIfCurrent(first);
    expect(store.value?.userId, second.userId);
  });

  test('two logins resolving reverse order retain newest identity', () async {
    final store = _Store();
    final oldGate = Completer<Map<String, Object?>>();
    final newGate = Completer<Map<String, Object?>>();
    final gateway = _Gateway()..loginGates = [oldGate, newGate];
    final subject = facade(gateway, store);
    final old = subject.login(_credentials);
    final newest = subject.login(_credentials);
    newGate.complete(_tokens(second));
    await newest;
    oldGate.complete(_tokens(first));
    await old;

    expect(store.value?.userId, 'second');
  });

  test('stale sessions 401 after new login preserves newer tokens', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..sessionsGate = Completer<List<Map<String, Object?>>>()
      ..loginResponses.add(_tokens(second));
    final subject = facade(gateway, store);
    final old = subject.listSessions();
    await gateway.sessionsStarted.future;
    await subject.login(_credentials);
    gateway.sessionsGate!.completeError(
      const AccountApiException('AUTH_SESSION_EXPIRED'),
    );
    expect(
      await old,
      isA<AccountFailureResult<List<AccountSession>>>().having(
        (result) => result.failure.code,
        'failure code',
        AccountFailureCode.sessionExpired,
      ),
    );

    expect(store.value?.userId, 'second');
    expect(gateway.sessionsBearer, 'first-access');
  });

  test('stale FCM authorization failure cannot affect a newer login', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..fcmGate = Completer<void>()
      ..loginResponses.add(_tokens(second));
    final controller = AccountController(facade(gateway, store));
    addTearDown(controller.dispose);

    final pending = controller.updateOwnFcmToken('synthetic-fcm-token');
    await gateway.fcmStarted.future;
    expect(gateway.fcmBearer, first.accessToken);
    expect(gateway.fcmDeviceId, first.deviceId);
    expect(gateway.fcmToken, 'synthetic-fcm-token');
    expect(await controller.login(_credentials), isA<AccountSuccess>());
    controller.state = AccountUiState(sessions: [_session('new-session')]);

    gateway.fcmGate!.completeError(
      const AccountApiException('AUTH_SESSION_EXPIRED'),
    );
    expect(
      await pending,
      isA<AccountFailureResult<void>>().having(
        (result) => result.failure.code,
        'failure code',
        AccountFailureCode.sessionExpired,
      ),
    );
    expect(store.value?.accessToken, second.accessToken);
    expect(store.value?.refreshToken, second.refreshToken);
    expect(controller.state.failure, isNull);
    expect(controller.state.sessions.single.sessionId, 'new-session');
  });

  test(
    'controller FCM update without a session does not reach the gateway',
    () async {
      final gateway = _Gateway();
      final controller = AccountController(facade(gateway, _Store()));
      addTearDown(controller.dispose);

      expect(
        await controller.updateOwnFcmToken('synthetic-fcm-token'),
        isA<AccountFailureResult<void>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.sessionExpired,
        ),
      );
      expect(gateway.calls, 0);
      expect(controller.state.failure?.code, AccountFailureCode.sessionExpired);
    },
  );

  test('device list crossing an account change is discarded', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..devicesGate = Completer<List<Map<String, Object?>>>()
      ..loginResponses.add(_tokens(second));
    final controller = AccountController(facade(gateway, store));
    final pending = controller.accountDevices();
    await gateway.devicesStarted.future;
    await controller.login(_credentials);
    gateway.devicesGate!.complete([_device(first)]);
    expect(await pending, isNull);
    expect(store.value?.userId, second.userId);
  });

  test(
    'registered device response is fenced across same-device account switch',
    () async {
      final store = _Store(first);
      final gateway = _Gateway()
        ..devicesGate = Completer<List<Map<String, Object?>>>()
        ..loginResponses.add(
          _tokens(
            const AccountTokenSet(
              accessToken: 'new-access',
              refreshToken: 'new-refresh',
              userId: 'another-user',
              deviceId: 'first-device',
            ),
          ),
        );
      final subject = facade(gateway, store);
      final pending = subject.registeredDevices();
      await gateway.devicesStarted.future;
      await subject.login(_credentials);
      gateway.devicesGate!.complete([_device(first)]);
      expect(
        await pending,
        isA<AccountFailureResult<List<RegisteredDeviceView>>>(),
      );
    },
  );

  test(
    'registered devices are discarded on logout and transitions are synchronous',
    () async {
      final store = _Store(first)..clearError = StateError('clear failed');
      final gateway = _Gateway()
        ..devicesGate = Completer<List<Map<String, Object?>>>();
      final controller = AccountController(facade(gateway, store));
      final events = <int>[];
      final subscription = controller.accountTransitions.listen(events.add);
      final pending = controller.registeredDevices();
      await gateway.devicesStarted.future;
      final logout = controller.confirmLogout();
      expect(events, [1]);
      expect(controller.accountGeneration, 1);
      expect(await logout, SignOutOutcome.localClearFailed);
      gateway.devicesGate!.complete([_device(first)]);
      expect(await pending, isNull);
      controller.dispose();
      expect(events, [1, 2]);
      expect(await controller.registeredDevices(), isNull);
      await subscription.cancel();
    },
  );

  test(
    'new device metadata reads are blocked while a newer login is pending',
    () async {
      final store = _Store(first);
      final loginGate = Completer<Map<String, Object?>>();
      final gateway = _Gateway()..loginGates = [loginGate];
      final controller = AccountController(facade(gateway, store));
      final login = controller.login(_credentials);
      expect(await controller.registeredDevices(), isNull);
      expect(gateway.devicesStarted.isCompleted, isFalse);
      loginGate.complete(_tokens(second));
      await login;
      expect(await controller.registeredDevices(), isEmpty);
      controller.dispose();
    },
  );

  test('role lookup crossing an account change is discarded', () async {
    final store = _Store(first);
    final gateway = _Gateway()
      ..devicesGate = Completer<List<Map<String, Object?>>>()
      ..loginResponses.add(_tokens(second));
    final controller = AccountController(facade(gateway, store));
    final pending = controller.authenticatedDeviceRole(first.deviceId);
    await gateway.devicesStarted.future;
    await controller.login(_credentials);
    gateway.devicesGate!.complete([_device(first)]);
    expect(await pending, isNull);
    expect(store.value?.userId, second.userId);
  });

  test('refresh is single-flight', () async {
    final store = _Store(first);
    final gateway = _Gateway()..refreshGate = Completer<Map<String, Object?>>();
    final subject = facade(gateway, store);
    final a = subject.refresh();
    final b = subject.refresh();
    gateway.refreshGate!.complete(_flat(first));
    final results = await Future.wait([a, b]);

    expect(gateway.refreshCalls, 1);
    expect(results, everyElement(isA<AccountSuccess<AccountTokenSet>>()));
    expect(store.value?.accessToken, 'first-access');
  });

  test(
    'device response superseded by refresh does not block later reads',
    () async {
      final store = _Store(first);
      final gateway = _Gateway()
        ..devicesGate = Completer<List<Map<String, Object?>>>()
        ..refreshGate = (Completer<Map<String, Object?>>()
          ..complete({
            ..._flat(first),
            'accessToken': 'rotated',
            'refreshToken': 'rotated-refresh',
          }));
      final controller = AccountController(facade(gateway, store));
      final pending = controller.registeredDevices();
      await gateway.devicesStarted.future;
      await controller.refresh();
      gateway.devicesGate!.complete([_device(first)]);
      expect(await pending, isNull);
      expect(controller.accountGeneration, 0);
      gateway.devicesGate = null;
      expect(await controller.registeredDevices(), isEmpty);
      controller.dispose();
    },
  );

  test(
    'refresh identity mismatch after newer login preserves newer tokens',
    () async {
      final store = _Store(first);
      final gateway = _Gateway()
        ..refreshGate = Completer<Map<String, Object?>>()
        ..loginResponses.add(_tokens(second));
      final subject = facade(gateway, store);
      final pending = subject.refresh();
      await gateway.refreshStarted.future;
      await subject.login(_credentials);
      gateway.refreshGate!.complete({
        'accessToken': 'bad',
        'refreshToken': 'bad',
        'userId': 'different',
        'deviceId': 'different',
      });
      expect(
        await pending,
        isA<AccountFailureResult<AccountTokenSet>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.malformedResponse,
        ),
      );

      expect(store.value?.userId, 'second');
    },
  );

  test(
    'late own-device revoke preserves a newer login to the same device',
    () async {
      final store = _Store(first);
      final gateway = _Gateway()
        ..revokeGate = Completer<void>()
        ..loginResponses.add({
          'tokens': {
            ..._flat(first),
            'accessToken': 'new-login-access',
            'refreshToken': 'new-login-refresh',
          },
        });
      final subject = facade(gateway, store);
      final revoke = subject.revokeDevice(first.deviceId);
      await gateway.revokeStarted.future;
      expect(
        await subject.login(_credentials),
        isA<AccountSuccess<LoginOutcome>>(),
      );
      gateway.revokeGate!.complete();
      expect(await revoke, isA<AccountSuccess<void>>());
      expect(store.value?.accessToken, 'new-login-access');
    },
  );

  test(
    'own-device revoke clear failure is typed and a retry clears tokens',
    () async {
      final store = _Store(first)..clearError = StateError('clear failed');
      final subject = facade(_Gateway(), store);
      expect(
        await subject.revokeDevice(first.deviceId),
        isA<AccountFailureResult<void>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.network,
        ),
      );
      store.clearError = null;
      expect(
        await subject.revokeDevice(first.deviceId),
        isA<AccountSuccess<void>>(),
      );
      expect(store.value, isNull);
    },
  );

  test(
    'own-device revoke clears credentials rotated before its response',
    () async {
      final store = _Store(first);
      final gateway = _Gateway()..revokeGate = Completer<void>();
      final subject = facade(gateway, store);
      final revoke = subject.revokeDevice(first.deviceId);
      await gateway.revokeStarted.future;
      gateway.refreshGate = Completer<Map<String, Object?>>()
        ..complete({
          ..._flat(first),
          'accessToken': 'rotated-access',
          'refreshToken': 'rotated-refresh',
        });
      expect(await subject.refresh(), isA<AccountSuccess<AccountTokenSet>>());
      expect(store.value?.accessToken, 'rotated-access');
      gateway.revokeGate!.complete();
      expect(await revoke, isA<AccountSuccess<void>>());
      expect(store.value, isNull);
    },
  );

  test(
    'authorization clear failure stays typed and token queue recovers',
    () async {
      final store = _Store(first)..clearError = StateError('clear failed');
      final gateway = _Gateway()
        ..sessionsGate = Completer<List<Map<String, Object?>>>();
      final subject = facade(gateway, store);
      final request = subject.listSessions();
      await gateway.sessionsStarted.future;
      gateway.sessionsGate!.completeError(
        const AccountApiException('AUTH_SESSION_EXPIRED'),
      );
      expect(
        await request,
        isA<AccountFailureResult<List<AccountSession>>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.network,
        ),
      );
      store.clearError = null;
      expect(await subject.logout(), isA<AccountSuccess<void>>());
      expect(store.value, isNull);
    },
  );

  test(
    'own-device revoke prevents a pending refresh from resurrecting tokens',
    () async {
      final store = _Store(first);
      final gateway = _Gateway()
        ..refreshGate = Completer<Map<String, Object?>>()
        ..revokeGate = Completer<void>();
      final subject = facade(gateway, store);
      final pendingRefresh = subject.refresh();
      await gateway.refreshStarted.future;
      final pendingRevoke = subject.revokeDevice('first-device');
      await gateway.revokeStarted.future;
      gateway.revokeGate!.complete();
      expect(await pendingRevoke, isA<AccountSuccess<void>>());
      gateway.refreshGate!.complete(_flat(first));
      expect(
        await pendingRefresh,
        isA<AccountFailureResult<AccountTokenSet>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.sessionExpired,
        ),
      );

      expect(store.value, isNull);
    },
  );

  test('storage errors are typed and do not poison later operations', () async {
    final store = _Store()..readError = StateError('secure store unavailable');
    final gateway = _Gateway();
    final subject = facade(gateway, store);

    final failed = await subject.refresh();
    store.readError = null;
    gateway.loginResponses.add(_tokens(second));
    final recovered = await subject.login(_credentials);

    expect(failed, isA<AccountFailureResult<AccountTokenSet>>());
    expect(recovered, isA<AccountSuccess<LoginOutcome>>());
    expect(store.value?.userId, 'second');
  });

  test(
    'storage write and clear failures are typed and queue recovers',
    () async {
      final store = _Store()..writeError = StateError('write failed');
      final gateway = _Gateway()
        ..loginResponses.addAll([_tokens(first), _tokens(second)]);
      final subject = facade(gateway, store);

      expect(
        await subject.login(_credentials),
        isA<AccountFailureResult<LoginOutcome>>(),
      );
      store.writeError = null;
      expect(
        await subject.login(_credentials),
        isA<AccountSuccess<LoginOutcome>>(),
      );
      store.clearError = StateError('clear failed');
      expect(await subject.logout(), isA<AccountFailureResult<void>>());
      store.clearError = null;
      expect(await subject.logout(), isA<AccountSuccess<void>>());
      expect(store.value, isNull);
    },
  );

  test(
    'controller revoke identity read crossing login issues no stale revoke',
    () async {
      final readGate = Completer<AccountTokenSet?>();
      final store = _Store(first)..readGates = [readGate];
      final gateway = _Gateway()..loginResponses.add(_tokens(second));
      final controller = AccountController(facade(gateway, store));

      final revoke = controller.revokeDevice('first-device');
      await store.readStarted.future;
      final login = controller.login(_credentials);
      readGate.complete(first);
      await login;
      await revoke;

      expect(gateway.revokeCalls, 0);
      expect(store.value?.userId, 'second');
    },
  );

  test('successful remote-device revoke preserves controller state', () async {
    final store = _Store(first);
    final gateway = _Gateway();
    final controller = AccountController(facade(gateway, store));
    controller.state = AccountUiState(sessions: [_session('retained')]);

    final result = await controller.revokeDevice('remote-device');

    expect(result, isA<AccountSuccess<void>>());
    expect(controller.state.sessions.single.sessionId, 'retained');
    expect(store.value?.userId, 'first');
    expect(gateway.revokeCalls, 1);
  });

  test(
    'controller identity-read failure is typed before device revoke',
    () async {
      final store = _Store(first)..readError = StateError('read failed');
      final gateway = _Gateway();
      final controller = AccountController(facade(gateway, store));
      addTearDown(controller.dispose);
      expect(
        await controller.revokeDevice(first.deviceId),
        isA<AccountFailureResult<void>>().having(
          (result) => result.failure.code,
          'failure code',
          AccountFailureCode.network,
        ),
      );
      expect(gateway.revokeCalls, 0);
      expect(controller.state.failure?.code, AccountFailureCode.network);
      expect(controller.state.isWorking, isFalse);
      store.readError = null;
      expect(
        await controller.revokeDevice('remote-device'),
        isA<AccountSuccess<void>>(),
      );
      expect(controller.state.failure, isNull);
      expect(store.value, same(first));
    },
  );

  test('disposed controller public entrypoints never start work', () async {
    final store = _Store(first);
    final gateway = _Gateway();
    final controller = AccountController(facade(gateway, store))..dispose();

    await controller.login(_credentials);
    await controller.register(_credentials);
    await controller.enroll(
      const DeviceEnrollmentRequest(
        enrollmentToken: 'token',
        role: 'SOURCE',
        platform: 'android',
        appVersion: '1',
        displayName: 'name',
        signingPublicKey: 'signing',
        encryptionPublicKey: 'encryption',
        proofSignature: 'proof',
      ),
    );
    await controller.refresh();
    await controller.logout();
    await controller.loadSessionHistory();
    await controller.loadSecurityAudit();
    await controller.loadLastLogin();
    await controller.loadSessionDetail('session');
    await controller.revokeSession('session');
    await controller.updateOwnFcmToken('token');
    await controller.revokeDevice('first-device');
    await controller.requestPasswordReset('a@b.c');
    await controller.resetPassword(token: 'reset', password: 'password');
    await controller.loadSessionsAndDevices();
    expect(await controller.accountDevices(), isNull);
    expect(await controller.authenticatedDeviceRole('first-device'), isNull);

    expect(gateway.calls, 0);
    expect(store.calls, 0);
  });
}

const _credentials = AccountCredentials(email: 'a@b.c', password: 'password');

Map<String, Object?> _device(AccountTokenSet tokens) => {
  'deviceId': tokens.deviceId,
  'role': 'MAIN',
  'status': 'ACTIVE',
  'displayName': 'Synthetic phone',
  'createdAt': '2026-01-01T00:00:00Z',
};

AccountSession _session(String id) => AccountSession(
  sessionId: id,
  deviceId: 'device',
  issuedAt: DateTime(2026),
  expiresAt: DateTime(2027),
  status: 'ACTIVE',
);

Map<String, Object?> _tokens(AccountTokenSet tokens) => {
  'tokens': {
    'accessToken': tokens.accessToken,
    'refreshToken': tokens.refreshToken,
    'userId': tokens.userId,
    'deviceId': tokens.deviceId,
  },
};

Map<String, Object?> _flat(AccountTokenSet tokens) => {
  'accessToken': tokens.accessToken,
  'refreshToken': tokens.refreshToken,
  'userId': tokens.userId,
  'deviceId': tokens.deviceId,
};

class _Store implements AccountTokenStore {
  _Store([this.value]);
  AccountTokenSet? value;
  Completer<void>? writeGate;
  Completer<void>? clearGate;
  Object? readError;
  Object? writeError;
  Object? clearError;
  bool partialClearError = false;
  List<Completer<AccountTokenSet?>> readGates = [];
  final writeStarted = Completer<void>();
  final readStarted = Completer<void>();
  final clearStarted = Completer<void>();
  int calls = 0;
  @override
  Future<void> clear() async {
    calls++;
    if (clearError != null) throw clearError!;
    if (partialClearError) {
      value = null;
      throw StateError('partial clear');
    }
    if (!clearStarted.isCompleted) clearStarted.complete();
    await clearGate?.future;
    value = null;
  }

  @override
  Future<AccountTokenSet?> read() async {
    calls++;
    if (!readStarted.isCompleted) readStarted.complete();
    if (readError != null) throw readError!;
    if (readGates.isNotEmpty) return readGates.removeAt(0).future;
    return value;
  }

  @override
  Future<void> write(AccountTokenSet tokens) async {
    calls++;
    if (writeError != null) throw writeError!;
    if (!writeStarted.isCompleted) writeStarted.complete();
    await writeGate?.future;
    value = tokens;
  }
}

class _Gateway implements AccountApiGateway {
  final loginResponses = <Map<String, Object?>>[];
  List<Completer<Map<String, Object?>>> loginGates = [];
  Completer<void>? logoutGate;
  Object? logoutError;
  final logoutStarted = Completer<void>();
  String? logoutBearer;
  Completer<List<Map<String, Object?>>>? sessionsGate;
  final sessionsStarted = Completer<void>();
  Completer<List<Map<String, Object?>>>? devicesGate;
  final devicesStarted = Completer<void>();
  String? sessionsBearer;
  Completer<Map<String, Object?>>? refreshGate;
  final refreshStarted = Completer<void>();
  Completer<void>? revokeGate;
  final revokeStarted = Completer<void>();
  Completer<void>? fcmGate;
  final fcmStarted = Completer<void>();
  String? fcmBearer;
  String? fcmDeviceId;
  String? fcmToken;
  int refreshCalls = 0;
  int revokeCalls = 0;
  int calls = 0;
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> r) async {
    calls++;
    if (loginGates.isNotEmpty) return loginGates.removeAt(0).future;
    return loginResponses.removeAt(0);
  }

  @override
  Future<void> logout(String a) async {
    calls++;
    logoutBearer = a;
    if (!logoutStarted.isCompleted) logoutStarted.complete();
    await logoutGate?.future;
    if (logoutError != null) throw logoutError!;
  }

  @override
  Future<Map<String, Object?>> refresh(String r) async {
    calls++;
    refreshCalls++;
    if (!refreshStarted.isCompleted) refreshStarted.complete();
    return refreshGate != null
        ? refreshGate!.future
        : _flat(
            const AccountTokenSet(
              accessToken: 'a',
              refreshToken: 'r',
              userId: 'u',
              deviceId: 'd',
            ),
          );
  }

  @override
  Future<List<Map<String, Object?>>> sessions(
    String a, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) async {
    calls++;
    sessionsBearer = a;
    if (!sessionsStarted.isCompleted) sessionsStarted.complete();
    return sessionsGate != null ? sessionsGate!.future : [];
  }

  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async {
    calls++;
    if (!devicesStarted.isCompleted) devicesStarted.complete();
    return devicesGate != null ? devicesGate!.future : [];
  }

  @override
  Future<void> revokeDevice(String accessToken, String deviceId) async {
    calls++;
    revokeCalls++;
    if (!revokeStarted.isCompleted) revokeStarted.complete();
    await revokeGate?.future;
  }

  @override
  Future<void> updateFcmToken(
    String accessToken,
    String deviceId,
    String? token,
  ) async {
    calls++;
    fcmBearer = accessToken;
    fcmDeviceId = deviceId;
    fcmToken = token;
    if (!fcmStarted.isCompleted) fcmStarted.complete();
    await fcmGate?.future;
  }

  @override
  noSuchMethod(Invocation invocation) {
    calls++;
    return super.noSuchMethod(invocation);
  }
}
