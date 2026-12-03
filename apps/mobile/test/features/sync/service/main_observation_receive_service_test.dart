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
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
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

class _Gateway implements AccountApiGateway {
  String status = 'ACTIVE';
  String role = 'MAIN';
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
  ObservationDrainStatus status = ObservationDrainStatus.quiescent;
  @override
  Future<ObservationDrainResult> drainFreshObservationPages({
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
    int maxPages = 20,
  }) async {
    calls++;
    await beforeRequest();
    if (gate != null) await gate!.future;
    await beforeRequest();
    return ObservationDrainResult(status, 1, 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UuidGateway implements AccountApiGateway {
  _UuidGateway(this.device);
  final String device;
  String role = 'MAIN';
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
      expect(relay.calls, 1);
      gateway.role = 'SOURCE';
      foreground.foreground(false);
      foreground.foreground(true);
      await settle();
      expect(relay.calls, 1);
      expect(builds, 3);
    },
  );

  test(
    'provider explicit check preserves statuses and rejects missing Main',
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
      for (final status in ObservationDrainStatus.values) {
        relay.status = status;
        final result = await service.checkNow(maxPages: 2);
        expect(result.status.name, status.name);
        expect(result.pages, 1);
      }
      gateway.status = 'REVOKED';
      await expectLater(service.checkNow(), throwsStateError);
      expect(relay.calls, ObservationDrainStatus.values.length);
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
      final gateway = _Gateway();
      final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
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
      final lifecycle = container.read(
        mainObservationForegroundServiceProvider,
      );
      Future<void> settle() async {
        for (var i = 0; i < 30; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      lifecycle.foreground(true);
      await settle();
      expect(transport.requests, 0);
      store.value = session;
      // The fake device list must identify this authenticated Main.
      final mainGateway = _UuidGateway(m);
      // A new account and lifecycle model a new authenticated app scope.
      lifecycle.foreground(false);
      final mainAccount = AccountSessionFacade(
        gateway: mainGateway,
        tokenStore: store,
      );
      final mainContainer = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(mainAccount),
          mainForegroundRelayProvider.overrideWith(
            (ref, run) async => (relay: relay, keys: keys),
          ),
        ],
      );
      addTearDown(mainContainer.dispose);
      final mainLifecycle = mainContainer.read(
        mainObservationForegroundServiceProvider,
      );
      mainLifecycle.foreground(true);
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
