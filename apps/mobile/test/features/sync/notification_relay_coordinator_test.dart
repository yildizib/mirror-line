import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart'
    show RelayEnvelopeRecord;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/service/foreground_notification_consent_service.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';

const tokens = AccountTokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  userId: 'user',
  deviceId: 'source',
);
final devices = [
  AccountDevice(
    deviceId: 'source',
    role: 'SOURCE',
    status: 'ACTIVE',
    displayName: '',
    createdAt: DateTime.utc(2026),
  ),
  AccountDevice(
    deviceId: 'main',
    role: 'MAIN',
    status: 'ACTIVE',
    displayName: '',
    createdAt: DateTime.utc(2026),
  ),
];

class _Tokens implements AccountTokenStore {
  AccountTokenSet? current = tokens;
  @override
  Future<AccountTokenSet?> read() async => current;
  @override
  Future<void> write(AccountTokenSet value) async => current = value;
  @override
  Future<void> clear() async => current = null;
}

class _Account implements AccountSessionFacade {
  _Account(this.tokenStore);
  @override
  final _Tokens tokenStore;
  List<AccountDevice> currentDevices = devices;
  bool fail = false;
  Completer<void>? block;
  Completer<void>? started;
  @override
  Future<AccountResult<List<AccountDevice>>> listDevices() async {
    if (block != null) {
      started?.complete();
      await block!.future;
    }
    if (fail) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    return AccountSuccess(currentDevices);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Keys implements KeyLifecycleFacade {
  bool trusted = true;
  String? failureCode;
  @override
  Future<DevicePublicKeyVersion> trustedPeerKey(
    String peerDeviceId, {
    int? verificationVersion,
  }) async {
    if (failureCode != null) throw KeyLifecycleException(failureCode!);
    if (!trusted) throw StateError('not compared');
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

class _Relay implements EncryptedRelayFacade {
  int enqueues = 0;
  int sends = 0;
  bool failEnqueue = false;
  bool failFlush = false;
  Map<String, Future<bool> Function()>? lastGuards;
  final List<String?> cursors = [];
  String? senderToCheck;
  bool? senderAllowed;
  String? failureCode;
  @override
  Future<String> enqueue({
    required String peerDeviceId,
    required String messageType,
    required List<int> plaintext,
    Future<void> Function()? beforeStore,
    CallSmsAuthorization? authorizeCallSms,
    bool Function({
      required String messageId,
      required String messageType,
      required String peerDeviceId,
    })?
    admissionCurrent,
  }) async {
    await beforeStore!();
    if (failEnqueue) throw StateError('store failed');
    enqueues++;
    return 'message';
  }

  @override
  Future<int> flushForegroundNotifications({
    required Map<String, Future<bool> Function()> guards,
  }) async {
    if (failFlush) throw StateError('send failed');
    lastGuards = guards;
    if (guards['message'] != null && await guards['message']!()) {
      sends++;
      return 1;
    }
    return 0;
  }

  @override
  Future<NotificationPullResult> pullForegroundNotifications({
    required Future<bool> Function(String senderDeviceId) allowSender,
    required NotificationEventDao notifications,
    required Future<void> Function() beforeOperation,
    String? initialCursor,
    Future<void> Function(String? cursor)? saveCursor,
  }) async {
    await beforeOperation();
    if (failureCode != null) throw RelayMailboxException(failureCode!);
    if (senderToCheck != null) {
      senderAllowed = await allowSender(senderToCheck!);
    }
    cursors.add(initialCursor);
    await saveCursor!(initialCursor == null ? 'p20' : null);
    return NotificationPullResult(
      received: initialCursor == null ? 0 : 1,
      hasMore: initialCursor == null,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Dao implements SyncPersistenceDao {
  int discarded = 0;
  @override
  Future<int> discardNotificationOutbox({
    required String userId,
    required String deviceId,
    Set<String>? messageIds,
  }) async {
    discarded++;
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StoredRelay implements EncryptedRelayFacade {
  _StoredRelay(this.dao, this.user, this.device, this.peer);
  final SyncPersistenceDao dao;
  final String user, device, peer;
  final ids = <String>[
    '33333333-3333-4333-8333-333333333333',
    '44444444-4444-4444-8444-444444444444',
  ];
  int index = 0;

  @override
  Future<String> enqueue({
    required String peerDeviceId,
    required String messageType,
    required List<int> plaintext,
    Future<void> Function()? beforeStore,
    CallSmsAuthorization? authorizeCallSms,
    bool Function({
      required String messageId,
      required String messageType,
      required String peerDeviceId,
    })?
    admissionCurrent,
  }) async {
    await beforeStore!();
    final id = ids[index++];
    await dao.storeEnvelope(
      RelayEnvelopeRecord(
        direction: 'outbox',
        messageId: id,
        protocolVersion: 1,
        messageType: messageType,
        senderUserId: user,
        senderDeviceId: device,
        recipientUserId: user,
        recipientDeviceId: peer,
        senderKeyVersion: 1,
        recipientKeyVersion: 1,
        nonce: Uint8List(12),
        ciphertext: Uint8List(16),
        signature: Uint8List(64),
        digest: Uint8List(32),
        createdAt: DateTime.now(),
      ),
      admissionCurrent: admissionCurrent == null
          ? null
          : () => admissionCurrent(
              messageId: id,
              messageType: messageType,
              peerDeviceId: peerDeviceId,
            ),
    );
    return id;
  }

  @override
  Future<int> flushForegroundNotifications({
    required Map<String, Future<bool> Function()> guards,
  }) async => throw StateError('offline');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('retry eligibility follows durable rows and current lease', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.instance.configureDatabase,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    addTearDown(db.close);
    // Key lifecycle is faked here; exercise real outbox and replay storage.
    await db.execute('PRAGMA foreign_keys = OFF');
    const user = '11111111-1111-4111-8111-111111111111';
    const source = '22222222-2222-4222-8222-222222222222';
    const main = '55555555-5555-4555-8555-555555555555';
    const scopeTokens = AccountTokenSet(
      accessToken: 'a',
      refreshToken: 'r',
      userId: user,
      deviceId: source,
    );
    final store = _Tokens()..current = scopeTokens;
    final account = _Account(store)
      ..currentDevices = [
        AccountDevice(
          deviceId: source,
          role: 'SOURCE',
          status: 'ACTIVE',
          displayName: '',
          createdAt: DateTime.utc(2026),
        ),
        AccountDevice(
          deviceId: main,
          role: 'MAIN',
          status: 'ACTIVE',
          displayName: '',
          createdAt: DateTime.utc(2026),
        ),
      ];
    final dao = SyncPersistenceDao.forDatabase(db);
    await dao.saveServerIdentity(user, source);
    final relay = _StoredRelay(dao, user, source, main);
    final consent = ForegroundNotificationConsentController();
    addTearDown(consent.dispose);
    final coordinator = NotificationRelayCoordinator(
      account: account,
      keys: _Keys(),
      relay: relay,
      dao: dao,
      consent: consent,
      tokens: scopeTokens,
      watched: (_) => true,
    );
    final scope = (await coordinator.scopeFor('example.app'))!;
    consent.start(
      packageName: 'example.app',
      userId: user,
      deviceId: source,
      peerId: main,
      sessionCurrent: scope.sessionCurrent,
    );
    final event = {
      'id': 'native',
      'packageName': 'example.app',
      'appName': 'App',
      'title': 'title',
      'text': 'body',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    expect(await coordinator.hasRetryableHeld(), isFalse);
    for (var i = 0; i < 2; i++) {
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(isA<NotificationRelayFailure>()),
      );
    }
    expect(await coordinator.hasRetryableHeld(), isTrue);
    await dao.acknowledgeEnvelope(user, source, relay.ids.first);
    final pending = await dao.pendingEnvelopes(
      'outbox',
      userId: user,
      deviceId: source,
    );
    expect(pending.map((row) => row.messageId), [relay.ids.last]);
    expect(await coordinator.hasRetryableHeld(), isTrue);
    store.current = null;
    expect(await coordinator.hasRetryableHeld(), isFalse);
    store.current = scopeTokens;
    expect(await coordinator.hasRetryableHeld(), isTrue);
    consent.stop();
    expect(await coordinator.hasRetryableHeld(), isFalse);
    await dao.acknowledgeEnvelope(user, source, relay.ids.last);
    expect(await coordinator.hasRetryableHeld(), isFalse);
  });
  test(
    'requires selected package, active trusted Main and current consent generation',
    () async {
      final store = _Tokens();
      final account = _Account(store);
      final keys = _Keys();
      final relay = _Relay();
      final dao = _Dao();
      final consent = ForegroundNotificationConsentController();
      var watched = true;
      final coordinator = NotificationRelayCoordinator(
        account: account,
        keys: keys,
        relay: relay,
        dao: dao,
        consent: consent,
        tokens: tokens,
        watched: (_) => watched,
      );
      final event = {
        'id': 'native',
        'packageName': 'example.app',
        'appName': 'App',
        'title': 'secret',
        'text': 'body',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      expect(await coordinator.scopeFor('example.app'), isNotNull);
      keys.trusted = false;
      expect(await coordinator.scopeFor('example.app'), isNull);
      keys.trusted = true;
      watched = false;
      expect(await coordinator.scopeFor('example.app'), isNull);
      watched = true;
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(
          isA<NotificationRelayFailure>().having(
            (e) => e.kind,
            'kind',
            NotificationRelayFailureKind.notQueued,
          ),
        ),
      );
      expect(relay.enqueues, 0);
      final scope = (await coordinator.scopeFor('example.app'))!;
      void start() => consent.start(
        packageName: 'example.app',
        userId: scope.userId,
        deviceId: scope.deviceId,
        peerId: scope.peerId,
        sessionCurrent: scope.sessionCurrent,
      );
      start();
      relay.failEnqueue = true;
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(
          isA<NotificationRelayFailure>().having(
            (e) => e.kind,
            'kind',
            NotificationRelayFailureKind.notQueued,
          ),
        ),
      );
      relay.failEnqueue = false;
      relay.failFlush = true;
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(
          isA<NotificationRelayFailure>().having(
            (e) => e.kind,
            'kind',
            NotificationRelayFailureKind.held,
          ),
        ),
      );
      relay.failFlush = false;
      relay.enqueues = 0;
      await coordinator.sendCaptured(
        event,
        expectedGeneration: consent.generation,
      );
      expect(relay.sends, 1);
      final oldGuard = relay.lastGuards!['message']!;
      final oldGeneration = consent.generation;
      consent.stop();
      expect(await coordinator.scopeFor('example.app'), isNotNull);
      start();
      expect(await oldGuard(), isFalse);
      // A native event delayed before coordinator resolution stays bound to A.
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: oldGeneration),
        throwsA(isA<NotificationRelayFailure>()),
      );
      expect(relay.enqueues, 1);
      // An event delayed inside account/provider work also cannot cross leases.
      final blocked = Completer<void>();
      account.block = blocked;
      account.started = Completer<void>();
      final pending = coordinator.sendCaptured(
        event,
        expectedGeneration: consent.generation,
      );
      await account.started!.future;
      consent.stop();
      start();
      blocked.complete();
      await expectLater(pending, throwsA(isA<NotificationRelayFailure>()));
      account.block = null;
      expect(relay.enqueues, 1);
      expect(relay.sends, 1);
      store.current = null;
      expect(await coordinator.scopeFor('example.app'), isNull);
      expect(await oldGuard(), isFalse);
      await coordinator.discardHeld();
      expect(dao.discarded, 1);
      consent.dispose();
    },
  );
  test(
    'offline admission requires the original online lease and rejects changed trust',
    () async {
      final store = _Tokens();
      final account = _Account(store);
      final keys = _Keys();
      final relay = _Relay();
      final consent = ForegroundNotificationConsentController();
      addTearDown(consent.dispose);
      final coordinator = NotificationRelayCoordinator(
        account: account,
        keys: keys,
        relay: relay,
        dao: _Dao(),
        consent: consent,
        tokens: tokens,
        watched: (package) => package == 'example.app',
      );
      final event = {
        'id': 'n',
        'packageName': 'example.app',
        'appName': 'App',
        'title': 'title',
        'text': 'body',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      account.fail = true;
      expect(await coordinator.scopeFor('example.app'), isNull);
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(
          isA<NotificationRelayFailure>().having(
            (e) => e.kind,
            'kind',
            NotificationRelayFailureKind.notQueued,
          ),
        ),
      );
      account.fail = false;
      final scope = (await coordinator.scopeFor('example.app'))!;
      consent.start(
        packageName: 'example.app',
        userId: scope.userId,
        deviceId: scope.deviceId,
        peerId: scope.peerId,
        sessionCurrent: scope.sessionCurrent,
      );
      keys.failureCode = 'KEY_CONTINUITY_INVALID';
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(
          isA<NotificationRelayFailure>().having(
            (e) => e.kind,
            'kind',
            NotificationRelayFailureKind.notQueued,
          ),
        ),
      );
      expect(relay.enqueues, 0);
      keys.failureCode = 'NETWORK_UNAVAILABLE';
      await expectLater(
        coordinator.sendCaptured(event, expectedGeneration: consent.generation),
        throwsA(
          isA<NotificationRelayFailure>().having(
            (e) => e.kind,
            'kind',
            NotificationRelayFailureKind.notQueued,
          ),
        ),
      );
      expect(relay.enqueues, 0);
    },
  );

  test(
    'Main continuation survives coordinator recreation and is cleared at end',
    () async {
      SharedPreferences.setMockInitialValues({});
      const mainTokens = AccountTokenSet(
        accessToken: 'a',
        refreshToken: 'r',
        userId: 'user',
        deviceId: 'main',
      );
      final store = _Tokens()..current = mainTokens;
      final account = _Account(store);
      final relay = _Relay();
      final consent = ForegroundNotificationConsentController();
      NotificationRelayCoordinator create() => NotificationRelayCoordinator(
        account: account,
        keys: _Keys(),
        relay: relay,
        dao: _Dao(),
        consent: consent,
        tokens: mainTokens,
        watched: (_) => true,
      );
      final first = await create().receive(foregroundCurrent: () async => true);
      expect(first.received, 0);
      expect(first.hasMore, isTrue);
      final second = await create().receive(
        foregroundCurrent: () async => true,
      );
      expect(second.received, 1);
      expect(second.hasMore, isFalse);
      expect(relay.cursors, [null, 'p20']);
      await create().receive(foregroundCurrent: () async => true);
      expect(relay.cursors.last, isNull);
      consent.dispose();
    },
  );
  test('source scope fails closed on device and session changes', () async {
    final store = _Tokens();
    final account = _Account(store);
    final keys = _Keys();
    final consent = ForegroundNotificationConsentController();
    final dao = _Dao();
    final coordinator = NotificationRelayCoordinator(
      account: account,
      keys: keys,
      relay: _Relay(),
      dao: dao,
      consent: consent,
      tokens: tokens,
      watched: (_) => true,
    );
    expect(await coordinator.scopeFor(''), isNull);
    account.fail = true;
    expect(await coordinator.scopeFor('example.app'), isNull);
    account.fail = false;
    account.currentDevices = [devices.first];
    expect(await coordinator.scopeFor('example.app'), isNull);
    account.currentDevices = [devices.last];
    expect(await coordinator.scopeFor('example.app'), isNull);
    account.currentDevices = devices;
    store.current = const AccountTokenSet(
      accessToken: 'new',
      refreshToken: 'r',
      userId: 'user',
      deviceId: 'source',
    );
    expect(await coordinator.scopeFor('example.app'), isNull);
    store.current = tokens;
    final scope = (await coordinator.scopeFor('example.app'))!;
    consent.start(
      packageName: 'example.app',
      userId: scope.userId,
      deviceId: scope.deviceId,
      peerId: scope.peerId,
      sessionCurrent: scope.sessionCurrent,
    );
    final event = {
      'id': 'n',
      'packageName': 'example.app',
      'appName': 'App',
      'title': 'title',
      'text': 'body',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    await coordinator.sendCaptured(
      event,
      expectedGeneration: consent.generation,
    );
    expect(await coordinator.flushHeld(), 1);
    consent.stop();
    expect(await coordinator.flushHeld(), 0);
    coordinator.dispose();
    expect(await coordinator.scopeFor('example.app'), isNull);
    await coordinator.discardHeld();
    expect(dao.discarded, greaterThanOrEqualTo(1));
    consent.dispose();
  });

  test(
    'receive checks active roles, trusted peer, session and cursor reset',
    () async {
      SharedPreferences.setMockInitialValues({});
      const mainTokens = AccountTokenSet(
        accessToken: 'a',
        refreshToken: 'r',
        userId: 'user',
        deviceId: 'main',
      );
      final store = _Tokens()..current = mainTokens;
      final account = _Account(store);
      final keys = _Keys();
      final relay = _Relay()..senderToCheck = 'source';
      final consent = ForegroundNotificationConsentController();
      final coordinator = NotificationRelayCoordinator(
        account: account,
        keys: keys,
        relay: relay,
        dao: _Dao(),
        consent: consent,
        tokens: mainTokens,
        watched: (_) => true,
      );
      await expectLater(
        coordinator.receive(foregroundCurrent: () async => false),
        throwsStateError,
      );
      account.fail = true;
      await expectLater(
        coordinator.receive(foregroundCurrent: () async => true),
        throwsStateError,
      );
      account.fail = false;
      account.currentDevices = [devices.first];
      await expectLater(
        coordinator.receive(foregroundCurrent: () async => true),
        throwsStateError,
      );
      account.currentDevices = devices;
      await coordinator.receive(foregroundCurrent: () async => true);
      expect(relay.senderAllowed, isTrue);
      keys.failureCode = 'KEY_CONTINUITY_INVALID';
      await coordinator.receive(foregroundCurrent: () async => true);
      expect(relay.senderAllowed, isFalse);
      keys.failureCode = 'NETWORK_UNAVAILABLE';
      await expectLater(
        coordinator.receive(foregroundCurrent: () async => true),
        throwsA(isA<KeyLifecycleException>()),
      );
      keys.failureCode = null;
      relay.failureCode = 'MAILBOX_CURSOR_INVALID';
      await expectLater(
        coordinator.receive(foregroundCurrent: () async => true),
        throwsA(isA<RelayMailboxException>()),
      );
      relay.failureCode = null;
      await coordinator.receive(foregroundCurrent: () async => true);
      expect(relay.cursors.last, isNull);
      store.current = null;
      await expectLater(
        coordinator.receive(foregroundCurrent: () async => true),
        throwsStateError,
      );
      consent.dispose();
    },
  );
}
