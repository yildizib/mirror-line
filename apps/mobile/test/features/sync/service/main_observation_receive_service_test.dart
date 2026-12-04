import 'dart:async';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_device_association_store.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/main_foreground_relay_composition.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/service/main_observation_receive_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_foreground_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_policy_service.dart';

const tokens = AccountTokenSet(
  userId: 'u',
  deviceId: 'm',
  accessToken: 'a',
  refreshToken: 'r',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = tokens;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet token) async {
    value = token;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class _FailAssociation implements AccountDeviceAssociationStore {
  @override
  Future<AccountDeviceAssociation?> read() async => null;
  @override
  Future<void> write(AccountDeviceAssociation association) async =>
      throw StateError('failed');
  @override
  Future<void> clear() async {}
}

class _Gateway implements AccountApiGateway {
  String status = 'ACTIVE';
  String role = 'MAIN';
  Map<String, Object?> loginResult = {
    'tokens': {
      'userId': 'u',
      'deviceId': 'm',
      'accessToken': 'a',
      'refreshToken': 'r',
    },
  };
  bool failLogin = false;
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async {
    if (failLogin) throw StateError('offline');
    return loginResult;
  }

  @override
  Future<Map<String, Object?>> enroll(Map<String, Object?> request) async => {
    'userId': 'u',
    'deviceId': 'm',
    'accessToken': 'a',
    'refreshToken': 'r',
  };
  @override
  Future<Map<String, Object?>> refresh(String token) async => {
    'userId': 'u',
    'deviceId': 'm',
    'accessToken': 'a2',
    'refreshToken': 'r2',
  };
  @override
  Future<List<Map<String, Object?>>> devices(String token) async => [
    {
      'deviceId': 'm',
      'role': role,
      'status': status,
      'displayName': 'Main',
      'createdAt': '2026-01-01T00:00:00Z',
    },
  ];
  @override
  Future<void> logout(String token) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Relay implements EncryptedRelayFacade {
  @override
  String get ownerUserId => 'u';
  @override
  String get ownerDeviceId => 'm';
  int calls = 0;
  Completer<void>? gate;
  @override
  Future<UnifiedObservationPage> scanUnifiedObservationPage({
    String? cursor,
    required Future<void> Function() beforeRequest,
  }) async {
    calls++;
    await beforeRequest();
    if (gate != null) await gate!.future;
    await beforeRequest();
    final delegate = EncryptedRelayFacade(
      keys: _Keys(),
      mailbox: RelayMailboxFacade(
        userId: 'u',
        deviceId: 'm',
        gateway: RelayMailboxGateway(_EmptyMailbox()),
        accessToken: () async => 'a',
      ),
      dao: SyncPersistenceDao(),
      sessionCurrent: () async => true,
    );
    return delegate.scanUnifiedObservationPage(beforeRequest: beforeRequest);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UuidGateway implements AccountApiGateway {
  _UuidGateway(this.device);
  final String device;
  String role = 'MAIN';
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async => {
    'tokens': {
      'userId': '11111111-1111-4111-8111-111111111111',
      'deviceId': device,
      'accessToken': 'a',
      'refreshToken': 'r',
    },
  };
  @override
  Future<List<Map<String, Object?>>> devices(String token) async => [
    {
      'deviceId': device,
      'role': role,
      'status': 'ACTIVE',
      'displayName': 'Main',
      'createdAt': '2026-01-01T00:00:00Z',
    },
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Keys implements KeyLifecycleFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyMailbox implements AccountHttpTransport {
  int requests = 0;
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests++;
    return const AccountHttpResponse(
      statusCode: 200,
      body: {'envelopes': [], 'nextCursor': null},
    );
  }
}

void main() {
  test(
    'fresh foreground scope follows login and switches without disposing shared relay',
    () async {
      final store = _Tokens()..value = null;
      final account = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: store,
      );
      final transport = _EmptyMailbox();
      var sharedDisposed = false;
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          mainForegroundTransportFactoryProvider.overrideWithValue(
            () => (transport: transport, close: () {}),
          ),
          encryptedRelayFacadeProvider.overrideWith((ref) async {
            ref.onDispose(() => sharedDisposed = true);
            return _Relay();
          }),
        ],
      );
      addTearDown(container.dispose);
      final shared = container.listen(encryptedRelayFacadeProvider, (_, _) {});
      addTearDown(shared.close);
      await container.read(encryptedRelayFacadeProvider.future);
      Future<({EncryptedRelayFacade relay, KeyLifecycleFacade keys})?>
      fresh() async {
        final provider = mainForegroundRelayProvider(Object());
        final subscription = container.listen(provider, (_, _) {});
        final value = await container.read(provider.future);
        subscription.close();
        return value;
      }

      expect(await fresh(), isNull);
      store.value = tokens;
      expect((await fresh())?.relay.ownerUserId, 'u');
      store.value = const AccountTokenSet(
        userId: 'other',
        deviceId: 'new',
        accessToken: 'b',
        refreshToken: 'r',
      );
      expect((await fresh())?.relay.ownerUserId, 'other');
      await account.logout();
      store.value = tokens;
      expect((await fresh())?.relay.ownerUserId, 'u');
      expect(sharedDisposed, isFalse);
      expect(transport.requests, 0);
    },
  );

  test(
    'foreground fence withdrawn while request is in flight prevents completion',
    () async {
      final account = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: _Tokens(),
      );
      final relay = _Relay()..gate = Completer<void>();
      final service = MainObservationReceiveService(
        relay: () async => relay,
        policy: MainObservationPolicyService(
          account: account,
          keys: () async => null,
        ),
      );
      var current = true;
      final pending = service.checkNow(current: () => current);
      while (relay.calls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      current = false;
      relay.gate!.complete();
      await expectLater(pending, throwsStateError);
    },
  );

  test(
    'production lifecycle provider refreshes per resume and rejects Source',
    () async {
      final store = _Tokens()..value = null;
      final gateway = _Gateway();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final relay = _Relay();
      var builds = 0;
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          mainForegroundRelayProvider.overrideWith((ref, run) async {
            builds++;
            return store.value == null ? null : (relay: relay, keys: _Keys());
          }),
        ],
      );
      addTearDown(container.dispose);
      final foreground = container.read(
        mainObservationForegroundServiceProvider,
      );
      Future<void> settle() async {
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      foreground.foreground(true);
      await settle();
      expect(relay.calls, 0);
      store.value = tokens;
      foreground.foreground(false);
      foreground.foreground(true);
      await settle();
      expect(relay.calls, 0);
      expect(builds, 0);
      await account.login(
        const AccountCredentials(email: 'a@example.com', password: 'secret'),
      );
      await settle();
      expect(relay.calls, 1);
      foreground.foreground(false);
      foreground.foreground(true);
      await settle();
      expect(relay.calls, 2);
      gateway.role = 'SOURCE';
      foreground.foreground(false);
      foreground.foreground(true);
      await settle();
      expect(relay.calls, 2);
      expect(builds, 3);
    },
  );

  test(
    'foreground login and completed enrollment trigger bounded Main check',
    () async {
      final store = _Tokens()..value = null;
      final gateway = _Gateway();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final relay = _Relay();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          mainForegroundRelayProvider.overrideWith(
            (ref, run) async =>
                store.value == null ? null : (relay: relay, keys: _Keys()),
          ),
        ],
      );
      addTearDown(container.dispose);
      final foreground = container.read(
        mainObservationForegroundServiceProvider,
      );
      Future<void> settle() async {
        for (var i = 0; i < 30; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      const credentials = AccountCredentials(
        email: 'a@example.com',
        password: 'secret',
      );
      foreground.foreground(true);
      await settle();
      expect(relay.calls, 0);
      gateway.failLogin = true;
      await account.login(credentials);
      await settle();
      expect(relay.calls, 0);
      gateway.failLogin = false;
      gateway.loginResult = {
        'enrollment': {
          'enrollmentToken': 'enroll',
          'enrollmentChallenge': 'challenge',
        },
      };
      await account.login(credentials);
      await settle();
      expect(relay.calls, 0);
      final enrolled = await account.enroll(
        const DeviceEnrollmentRequest(
          enrollmentToken: 'enroll',
          role: 'MAIN',
          platform: 'android',
          appVersion: '1',
          displayName: 'Main',
          signingPublicKey: 's',
          encryptionPublicKey: 'e',
          proofSignature: 'p',
        ),
      );
      await settle();
      expect(relay.calls, 0);
      final lease = await account.leaseFor(
        (enrolled as AccountSuccess<AccountTokenSet>).value,
      );
      await account.completeEnrollment(lease!);
      await settle();
      expect(relay.calls, 1);
      await account.logout();
      gateway.role = 'SOURCE';
      gateway.loginResult = {
        'tokens': {
          'userId': 'u',
          'deviceId': 'm',
          'accessToken': 'a',
          'refreshToken': 'r',
        },
      };
      await account.login(credentials);
      await settle();
      expect(relay.calls, 1);
      await account.logout();
      gateway.role = 'MAIN';
      await account.login(credentials);
      await settle();
      expect(relay.calls, 2);
      await account.refresh();
      foreground.foreground(false);
      foreground.foreground(true);
      await settle();
      expect(relay.calls, 2);
    },
  );

  test('resume after failed association write never pulls', () async {
    final store = _Tokens()..value = null;
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: store,
      associationStore: _FailAssociation(),
    );
    final relay = _Relay();
    final container = ProviderContainer(
      overrides: [
        accountSessionFacadeProvider.overrideWithValue(account),
        mainForegroundRelayProvider.overrideWith(
          (ref, run) async =>
              store.value == null ? null : (relay: relay, keys: _Keys()),
        ),
      ],
    );
    addTearDown(container.dispose);
    final result = await account.login(
      const AccountCredentials(email: 'a@example.com', password: 'secret'),
      deviceId: 'm',
    );
    expect(result, isA<AccountFailureResult<LoginOutcome>>());
    final foreground = container.read(mainObservationForegroundServiceProvider);
    foreground.foreground(true);
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(relay.calls, 0);
  });

  test('fresh provider with persisted token starts disarmed', () async {
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: _Tokens(),
    );
    final relay = _Relay();
    var compositions = 0;
    final container = ProviderContainer(
      overrides: [
        accountSessionFacadeProvider.overrideWithValue(account),
        mainForegroundRelayProvider.overrideWith((ref, run) async {
          compositions++;
          return (relay: relay, keys: _Keys());
        }),
      ],
    );
    addTearDown(container.dispose);
    final foreground = container.read(mainObservationForegroundServiceProvider);
    foreground.foreground(true);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    foreground.foreground(false);
    foreground.foreground(true);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(compositions, 0);
    expect(relay.calls, 0);
  });

  test(
    'provider explicit check reports empty head and rejects missing Main',
    () async {
      final store = _Tokens();
      final gateway = _Gateway();
      final relay = _Relay();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          encryptedRelayFacadeProvider.overrideWith((ref) async => relay),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        mainObservationReceiveServiceProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      final service = sub.read();
      expect(relay.calls, 0);
      final result = await service.checkNow(maxPages: 2);
      expect(result.status, MainObservationCheckStatus.quiescent);
      expect(result.pages, 1);
      gateway.status = 'REVOKED';
      await expectLater(service.checkNow(), throwsStateError);
      expect(relay.calls, 1);
      await expectLater(service.checkNow(maxPages: 21), throwsArgumentError);
    },
  );
  test(
    'same owner excludes concurrent services and logout ABA fences late result',
    () async {
      final store = _Tokens();
      final account = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: store,
      );
      final relay = _Relay()..gate = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          encryptedRelayFacadeProvider.overrideWith((ref) async => relay),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        mainObservationReceiveServiceProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      final first = sub.read().checkNow();
      while (relay.calls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final other = MainObservationReceiveService(
        relay: () async => relay,
        policy: container.read(mainObservationPolicyServiceProvider),
      );
      await expectLater(other.checkNow(), throwsStateError);
      await account.logout();
      store.value = tokens;
      relay.gate!.complete();
      await expectLater(first, throwsStateError);
      expect(relay.calls, 1);
    },
  );
  test(
    'real SQLite and mailbox empty scan runs only on explicit check',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final store = _Tokens();
      const u = '11111111-1111-4111-8111-111111111111';
      const m = '22222222-2222-4222-8222-222222222222';
      store.value = const AccountTokenSet(
        userId: u,
        deviceId: m,
        accessToken: 'a',
        refreshToken: 'r',
      );
      final gateway = _UuidGateway(m);
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
      final transport = _EmptyMailbox();
      final relay = EncryptedRelayFacade(
        keys: _Keys(),
        mailbox: RelayMailboxFacade(
          userId: u,
          deviceId: m,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'a',
        ),
        dao: SyncPersistenceDao.forDatabase(db),
        sessionCurrent: () async => true,
      );
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          encryptedRelayFacadeProvider.overrideWith((ref) async => relay),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        mainObservationReceiveServiceProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      expect(transport.requests, 0);
      final result = await sub.read().checkNow();
      expect(result.status, MainObservationCheckStatus.quiescent);
      expect(result.processed, 0);
      expect(transport.requests, 1);
    },
  );
  test(
    'foreground lifecycle reaches real SQLite and mailbox with Main policy',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final store = _Tokens();
      const u = '11111111-1111-4111-8111-111111111111';
      const m = '22222222-2222-4222-8222-222222222222';
      const session = AccountTokenSet(
        userId: u,
        deviceId: m,
        accessToken: 'a',
        refreshToken: 'r',
      );
      store.value = null;
      final mainGateway = _UuidGateway(m);
      final account = AccountSessionFacade(
        gateway: mainGateway,
        tokenStore: store,
      );
      final transport = _EmptyMailbox();
      final keys = _Keys();
      final relay = EncryptedRelayFacade(
        keys: keys,
        mailbox: RelayMailboxFacade(
          userId: u,
          deviceId: m,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'a',
        ),
        dao: SyncPersistenceDao.forDatabase(db),
        sessionCurrent: () async => true,
      );
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          mainForegroundRelayProvider.overrideWith(
            (ref, run) async =>
                store.value == null ? null : (relay: relay, keys: keys),
          ),
        ],
      );
      addTearDown(container.dispose);
      final mainLifecycle = container.read(
        mainObservationForegroundServiceProvider,
      );
      Future<void> settle() async {
        for (var i = 0; i < 30; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      mainLifecycle.foreground(true);
      await settle();
      expect(transport.requests, 0);
      store.value = session;
      mainLifecycle.foreground(false);
      mainLifecycle.foreground(true);
      await settle();
      expect(transport.requests, 0);
      await account.login(
        const AccountCredentials(email: 'a@example.com', password: 'secret'),
      );
      await settle();
      expect(transport.requests, 1);
      expect(
        mainLifecycle.lastResult?.status,
        MainObservationCheckStatus.quiescent,
      );
      mainLifecycle.foreground(false);
      await settle();
      expect(transport.requests, 1);
      mainLifecycle.foreground(true);
      await settle();
      expect(transport.requests, 2);
      mainGateway.role = 'SOURCE';
      mainLifecycle.foreground(false);
      mainLifecycle.foreground(true);
      await settle();
      expect(transport.requests, 2);
    },
  );

  test('missing relay is unavailable', () async {
    final container = ProviderContainer(
      overrides: [
        encryptedRelayFacadeProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(
      mainObservationReceiveServiceProvider,
      (_, _) {},
    );
    addTearDown(sub.close);
    await expectLater(sub.read().checkNow(), throwsStateError);
  });
}
