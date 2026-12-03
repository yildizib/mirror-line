import 'dart:async';
import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/main_observation_history_composition_provider.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_dependencies.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_call_observation_history_facade.dart';
import 'package:mirrorline/features/sync/facade/main_sms_observation_history_facade.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';
import 'package:mirrorline/features/sync/ui_service/main_observation_history_controller.dart';
import 'package:mirrorline/features/sync/service/main_call_observation_history_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const user = '11111111-1111-4111-8111-111111111111';
const mainDevice = '22222222-2222-4222-8222-222222222222';
const source = '33333333-3333-4333-8333-333333333333';
const other = '44444444-4444-4444-8444-444444444444';
const tokens = AccountTokenSet(
  userId: user,
  deviceId: mainDevice,
  accessToken: 'a',
  refreshToken: 'r',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = tokens;
  Future<void> Function()? beforeRead;
  @override
  Future<AccountTokenSet?> read() async {
    final snapshot = value;
    final callback = beforeRead;
    beforeRead = null;
    await callback?.call();
    return snapshot;
  }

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
  String role = 'MAIN';
  String status = 'ACTIVE';
  bool fail = false;
  Completer<void>? started;
  Completer<void>? gate;
  @override
  Future<List<Map<String, Object?>>> devices(String token) async {
    if (fail) throw StateError('offline');
    if (started != null && !started!.isCompleted) started!.complete();
    await gate?.future;
    return [
      {
        'deviceId': mainDevice,
        'role': role,
        'status': status,
        'displayName': 'Main',
        'createdAt': '2026-01-01T00:00:00Z',
      },
    ];
  }

  @override
  Future<void> logout(String token) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Database db;
  late _Tokens tokensStore;
  late AccountSessionFacade account;
  final key = SecretKey(List.filled(32, 7));
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    tokensStore = _Tokens();
    account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: tokensStore,
    );
  });
  tearDown(() => db.close());
  Future<void> seed(
    String id,
    int at, {
    String owner = user,
    String device = mainDevice,
    String? encrypted,
  }) async {
    final event = RelayCallObservation(
      callId: id,
      number: 'private-number',
      contactName: '',
      observedAt: at,
      notAfter: at + 1000,
    );
    await db.insert('relay_call_observation', {
      'owner_user_id': owner,
      'owner_device_id': device,
      'sender_user_id': owner,
      'sender_device_id': source,
      'message_id': id,
      'observed_at': at,
      'encrypted_payload':
          encrypted ??
          await LocalStorageCrypto.encrypt(
            key,
            StoredRelayObservation(
              ownerUserId: owner,
              ownerDeviceId: device,
              senderUserId: owner,
              senderDeviceId: source,
              messageId: id,
              observedAt: at,
              messageType: RelayCallObservation.messageType,
              payload: utf8.decode(event.encode()),
            ).encode(),
          ),
    });
  }

  MainCallObservationHistoryService service({
    Future<SecretKey> Function()? loader,
  }) => MainCallObservationHistoryService(
    MainCallObservationHistoryFacade(
      account: account,
      dao: SyncPersistenceDao.forDatabase(db),
      keyLoader: loader ?? () async => key,
    ),
  );
  test('captureCurrent returns only current Main scoped history', () async {
    const id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    await seed(id, 100);
    await seed(id, 200, owner: other, device: other);
    final reader = await service().captureCurrent();
    expect(reader, isNotNull);
    final page = await reader!.read(limit: 1);
    expect(page.items.single.number, 'private-number');
    expect(page.items.single.observedAt, 100);
    tokensStore.value = null;
    expect(await service().captureCurrent(), isNull);
  });
  test(
    'captureCurrent denies wrong role, revoked or unavailable Main',
    () async {
      final gateway = _Gateway()..status = 'REVOKED';
      account = AccountSessionFacade(gateway: gateway, tokenStore: tokensStore);
      expect(await service().captureCurrent(), isNull);
      gateway.status = 'ACTIVE';
      gateway.role = 'SOURCE';
      expect(await service().captureCurrent(), isNull);
      gateway.role = 'MAIN';
      gateway.fail = true;
      expect(await service().captureCurrent(), isNull);
    },
  );
  test('captureCurrent rejects same-token ABA during role check', () async {
    final gateway = _Gateway()
      ..started = Completer<void>()
      ..gate = Completer<void>();
    account = AccountSessionFacade(gateway: gateway, tokenStore: tokensStore);
    final pending = service().captureCurrent();
    await gateway.started!.future;
    await account.logout();
    tokensStore.value = tokens;
    gateway.gate!.complete();
    expect(await pending, isNull);
  });
  test(
    'captureCurrent rejects same-token ABA during initial token read',
    () async {
      final started = Completer<void>();
      final gate = Completer<void>();
      tokensStore.beforeRead = () async {
        started.complete();
        await gate.future;
      };
      final pending = service().captureCurrent();
      await started.future;
      await account.logout();
      tokensStore.value = tokens;
      gate.complete();
      expect(await pending, isNull);
    },
  );
  test(
    'presentation reads separate pages and clears on account transition',
    () async {
      for (var i = 0; i < 51; i++) {
        final id = 'aaaaaaaa-aaaa-4aaa-8aaa-${i.toString().padLeft(12, '0')}';
        await seed(id, 100 + i);
        final event = RelaySmsIncomingPayload(
          id: id,
          address: 'number',
          body: 'body $i',
          threadId: '',
          contactName: '',
          timestamp: 100 + i,
          notAfter: 1100 + i,
        );
        final wrapped = StoredRelayObservation(
          ownerUserId: user,
          ownerDeviceId: mainDevice,
          senderUserId: user,
          senderDeviceId: source,
          messageId: id,
          observedAt: 100 + i,
          messageType: RelaySmsIncomingPayload.messageType,
          payload: utf8.decode(event.encode()),
        );
        await db.insert('relay_sms_observation', {
          'owner_user_id': user,
          'owner_device_id': mainDevice,
          'sender_user_id': user,
          'sender_device_id': source,
          'message_id': id,
          'observed_at': 100 + i,
          'encrypted_payload': await LocalStorageCrypto.encrypt(
            key,
            wrapped.encode(),
          ),
        });
      }
      final controller = MainObservationHistoryController(
        calls: service(),
        sms: MainSmsObservationHistoryService(
          MainSmsObservationHistoryFacade(
            account: account,
            dao: SyncPersistenceDao.forDatabase(db),
            keyLoader: () async => key,
          ),
        ),
      );
      addTearDown(controller.dispose);
      await controller.open(userId: user, deviceId: mainDevice);
      expect(controller.unavailable, false);
      expect(controller.calls.length, 50);
      expect(controller.messages.length, 50);
      expect(controller.messages.first.body, 'body 50');
      expect(controller.moreCalls, true);
      expect(controller.moreMessages, true);
      await controller.loadMoreCalls();
      await controller.loadMoreMessages();
      expect(controller.calls.length, 51);
      expect(controller.messages.length, 51);
      expect(controller.messages.last.body, 'body 0');
      expect(controller.moreCalls, false);
      expect(controller.moreMessages, false);
      await account.logout();
      controller.clear();
      tokensStore.value = tokens;
      expect(controller.calls, isEmpty);
      expect(controller.messages, isEmpty);
      await controller.open(userId: user, deviceId: mainDevice);
      expect(controller.calls.length, 50);
    },
  );
  test(
    'composed histories enforce Main role and session on every read',
    () async {
      final gateway = _Gateway();
      account = AccountSessionFacade(gateway: gateway, tokenStore: tokensStore);
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          encryptedRelayDaoProvider.overrideWithValue(
            SyncPersistenceDao.forDatabase(db),
          ),
          mainObservationHistoryKeyLoaderProvider.overrideWithValue(
            () async => key,
          ),
        ],
      );
      addTearDown(container.dispose);
      final calls = container.read(mainCallObservationHistoryServiceProvider)!;
      final sms = container.read(mainSmsObservationHistoryServiceProvider)!;
      final callHistory = (await calls.capture(
        userId: user,
        deviceId: mainDevice,
      ))!;
      final smsHistory = (await sms.capture(
        userId: user,
        deviceId: mainDevice,
      ))!;
      expect((await callHistory.read()).items, isEmpty);
      expect((await smsHistory.read()).items, isEmpty);
      gateway.role = 'SOURCE';
      await expectLater(callHistory.read(), throwsStateError);
      await expectLater(smsHistory.read(), throwsStateError);
      expect(await calls.capture(userId: user, deviceId: mainDevice), isNull);
      expect(await sms.capture(userId: user, deviceId: mainDevice), isNull);
      gateway.role = 'MAIN';
      await account.logout();
      tokensStore.value = tokens;
      await expectLater(callHistory.read(), throwsStateError);
      await expectLater(smsHistory.read(), throwsStateError);
    },
  );
  test('encrypted pages stay scoped and keyset ordered', () async {
    const one = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const two = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
    await seed(one, 100);
    await seed(two, 100);
    await seed(one, 110, owner: other, device: other);
    final raw = await db.query('relay_call_observation');
    expect(
      raw.every(
        (r) => !(r['encrypted_payload'] as String).contains('private-number'),
      ),
      true,
    );
    expect(await service().capture(userId: other, deviceId: other), isNull);
    final history = (await service().capture(
      userId: user,
      deviceId: mainDevice,
    ))!;
    final first = await history.read(limit: 1);
    expect(first.items.single.callId, two);
    final next = await history.read(limit: 1, before: first.next);
    expect(next.items.single.callId, one);
    expect(next.items.single.number, 'private-number');
    expect(next.items.single.senderDeviceId, source);
  });
  test('corrupt ciphertext or wrong key fails closed', () async {
    await seed(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      100,
      encrypted: 'v1:corrupt',
    );
    final history = (await service().capture(
      userId: user,
      deviceId: mainDevice,
    ))!;
    await expectLater(history.read(), throwsA(anything));
    await db.delete('relay_call_observation');
    await seed('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 100);
    final wrong = (await service(
      loader: () async => SecretKey(List.filled(32, 8)),
    ).capture(userId: user, deviceId: mainDevice))!;
    await expectLater(wrong.read(), throwsA(anything));
  });
  test('late read and same-token logout ABA fail closed', () async {
    await seed('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 100);
    final started = Completer<void>();
    final gate = Completer<SecretKey>();
    final history = (await service(
      loader: () {
        started.complete();
        return gate.future;
      },
    ).capture(userId: user, deviceId: mainDevice))!;
    final pending = history.read();
    await started.future;
    await account.logout();
    tokensStore.value = tokens;
    gate.complete(key);
    await expectLater(pending, throwsStateError);
    await expectLater(history.read(), throwsStateError);
  });
  test('revoked Main role prevents capture and read', () async {
    final gateway = _Gateway();
    account = AccountSessionFacade(gateway: gateway, tokenStore: tokensStore);
    final history = (await service().capture(
      userId: user,
      deviceId: mainDevice,
    ))!;
    gateway.status = 'REVOKED';
    await expectLater(history.read(), throwsStateError);
    expect(await service().capture(userId: user, deviceId: mainDevice), isNull);
  });
  test('misattributed source fails the whole page', () async {
    await seed('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 100);
    await db.update('relay_call_observation', {'sender_user_id': other});
    final history = (await service().capture(
      userId: user,
      deviceId: mainDevice,
    ))!;
    await expectLater(history.read(), throwsStateError);
  });
  test(
    'Main revocation while decryption is pending rejects the page',
    () async {
      final gateway = _Gateway();
      account = AccountSessionFacade(gateway: gateway, tokenStore: tokensStore);
      await seed('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 100);
      final started = Completer<void>();
      final gate = Completer<SecretKey>();
      final history = (await service(
        loader: () {
          started.complete();
          return gate.future;
        },
      ).capture(userId: user, deviceId: mainDevice))!;
      final pending = history.read();
      await started.future;
      gateway.status = 'REVOKED';
      gate.complete(key);
      await expectLater(pending, throwsStateError);
    },
  );
  test(
    'ciphertext swapping and sender tampering fail closed at same timestamp',
    () async {
      const first = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      const second = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      await seed(first, 100);
      await seed(second, 100);
      final rows = await db.query(
        'relay_call_observation',
        orderBy: 'message_id',
      );
      await db.update(
        'relay_call_observation',
        {'encrypted_payload': rows.last['encrypted_payload']},
        where: 'message_id = ?',
        whereArgs: [first],
      );
      final history = (await service().capture(
        userId: user,
        deviceId: mainDevice,
      ))!;
      await expectLater(history.read(), throwsA(anything));
      await db.delete('relay_call_observation');
      await seed(first, 100);
      await db.update('relay_call_observation', {'sender_device_id': other});
      await expectLater(history.read(), throwsA(anything));
    },
  );
  test('rejects encrypted sms wrapper in call projection table', () async {
    const id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    await seed(id, 100);
    final event = const RelaySmsIncomingPayload(
      id: 'sms',
      address: '',
      contactName: '',
      body: '',
      threadId: '',
      timestamp: 100,
      notAfter: 101,
    );
    final wrapped = StoredRelayObservation(
      ownerUserId: user,
      ownerDeviceId: mainDevice,
      senderUserId: user,
      senderDeviceId: source,
      messageId: id,
      observedAt: 100,
      messageType: RelaySmsIncomingPayload.messageType,
      payload: utf8.decode(event.encode()),
    );
    await db.update('relay_call_observation', {
      'encrypted_payload': await LocalStorageCrypto.encrypt(
        key,
        wrapped.encode(),
      ),
    });
    final history = (await service().capture(
      userId: user,
      deviceId: mainDevice,
    ))!;
    await expectLater(history.read(), throwsStateError);
  });
}
