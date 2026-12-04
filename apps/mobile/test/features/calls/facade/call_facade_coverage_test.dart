import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/service/source_call_observation_service.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoTokens implements AccountTokenStore {
  @override
  Future<AccountTokenSet?> read() async => null;
  @override
  Future<void> write(AccountTokenSet tokens) async {}
  @override
  Future<void> clear() async {}
}

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _Relay implements EncryptedRelayFacade {
  @override
  String get ownerUserId => 'user';
  @override
  String get ownerDeviceId => 'source';
  RelayCallObservation? saved;
  int sends = 0;
  bool fail = false;

  @override
  Future<({String messageId, T guard})> enqueueSequencedCall<T>({
    required String peerDeviceId,
    required String callId,
    required String messageType,
    required List<int> Function(int sequence) buildPayload,
    required T Function() newGuard,
    required CallSmsAuthorization Function(T guard) authorization,
    required bool Function(T guard, String id, String type, String peer)
    admissionCurrent,
  }) async {
    if (fail) throw StateError('unavailable');
    final guard = newGuard();
    if (!await authorization(guard)(
          messageType: messageType,
          peerDeviceId: peerDeviceId,
          messageId: 'message',
        ) ||
        !admissionCurrent(guard, 'message', messageType, peerDeviceId)) {
      throw StateError('denied');
    }
    saved = RelayCallObservation.decode(buildPayload(0));
    return (messageId: 'message', guard: guard);
  }

  @override
  Future<bool> flushObservation({
    required String messageId,
    required String messageType,
    required String peerDeviceId,
    required CallSmsAuthorization authorize,
  }) async {
    if (!await authorize(
      messageId: messageId,
      messageType: messageType,
      peerDeviceId: peerDeviceId,
    )) {
      throw StateError('denied');
    }
    sends++;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late List<MapEntry<String, Map<String, dynamic>>> sent;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('call_facade_coverage');
    PathProviderPlatform.instance = _PathProvider(tempDir.path);
    sent = [];
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer container() {
    final value = ProviderContainer(
      overrides: [
        callFacadeProvider.overrideWith(
          (ref) => CallFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => false,
            sendOrQueue: (type, payload) async {
              sent.add(MapEntry(type, payload));
              return true;
            },
            notify:
                ({
                  required int id,
                  required String title,
                  required String body,
                  NotificationPayload? payload,
                }) async {},
          ),
        ),
      ],
    );
    addTearDown(value.dispose);
    return value;
  }

  CallEvent call(String id, {String status = 'ringing'}) => CallEvent(
    id: id,
    direction: 'incoming',
    number: '+15550001',
    contactName: 'Ada',
    timestamp: DateTime.utc(2026, 1, 1),
    encrypted: '',
    status: status,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  test(
    'server ringing queues only; explicit retry sends, no LAN fallback',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      final now = DateTime.utc(2026, 1, 1);
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      addTearDown(consent.dispose);
      consent.foreground(true);
      expect(await consent.grant(SourcePurpose.callObservation), isTrue);
      final lease = consent.capture(SourcePurpose.callObservation)!;
      final relay = _Relay();
      final service = SourceCallObservationService(
        calls: facade,
        outbox: SourceObservationOutboxService(
          relay: relay,
          consent: consent,
          clock: () => now,
        ),
      );
      final id = await service.recordAndQueue(
        {'state': 'RINGING', 'number': '123'},
        id: 'call',
        now: now,
        lease: lease,
      );
      expect((await facade.loadRecent(limit: 10)).single.id, 'call');
      expect(relay.saved!.callId, 'call');
      expect(relay.saved!.notAfter, now.millisecondsSinceEpoch + 600000);
      expect(relay.sends, 0);
      expect(sent, isEmpty);
      expect(await service.retry(id), isTrue);
      expect(relay.sends, 1);
      expect(sent, isEmpty);

      // Server-selected ringing cannot leak later call transitions to LAN.
      await facade.handleNativeEvent(
        {'state': 'RINGING_UPDATE', 'contactName': 'Updated'},
        id: 'ignored',
        now: now,
      );
      await facade.handleNativeEvent(
        {'state': 'MISSED', 'number': '123'},
        id: 'ignored',
        now: now,
      );
      expect((await facade.loadRecent(limit: 10)).single.status, 'missed');
      expect(sent, isEmpty);

      relay.fail = true;
      await expectLater(
        service.recordAndQueue(
          {'state': 'RINGING'},
          id: 'failed',
          now: now,
          lease: lease,
        ),
        throwsStateError,
      );
      expect(
        (await facade.loadRecent(limit: 10)).map((e) => e.id),
        contains('failed'),
      );
      expect(sent, isEmpty);
      await expectLater(
        service.recordAndQueue(
          {'state': 'MISSED'},
          id: 'status',
          now: now,
          lease: lease,
        ),
        throwsArgumentError,
      );
      expect(sent, isEmpty);
    },
  );

  test('failed correlated insertion does not replace active owner', () async {
    final facade = container().read(callFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 1);
    const a = '11111111-1111-4111-8111-111111111111';
    const b = '22222222-2222-4222-8222-222222222222';
    await facade.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': a},
      id: 'a',
      now: now,
    );
    final db = await AppDatabase.instance.database;
    await db.execute(
      "CREATE TRIGGER fail_call BEFORE INSERT ON call_event "
      "WHEN NEW.id = 'fail' BEGIN SELECT RAISE(ABORT, 'failure'); END",
    );
    await facade.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': b},
      id: 'fail',
      now: now,
    );
    await facade.handleNativeEvent(
      {'state': 'MISSED', 'callGeneration': a},
      id: 'unused',
      now: now,
    );
    final rows = await facade.loadRecent(limit: 10);
    expect(rows.single.id, 'a');
    expect(rows.single.status, 'missed');
    expect(sent.last.value['id'], 'a');
  });

  test('server-owned A cannot leak its late status to legacy B', () async {
    final facade = container().read(callFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 1);
    const a = '11111111-1111-4111-8111-111111111111';
    const b = '22222222-2222-4222-8222-222222222222';
    await facade.recordNativeRinging(
      {'state': 'RINGING', 'callGeneration': a},
      id: 'a',
      now: now,
    );
    await facade.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': b},
      id: 'b',
      now: now,
    );
    final before = sent.length;
    await facade.handleNativeEvent(
      {'state': 'MISSED', 'callGeneration': a},
      id: 'unused',
      now: now,
    );
    expect(sent, hasLength(before));
    final rows = await facade.loadRecent(limit: 10);
    expect(rows.singleWhere((row) => row.id == 'a').status, 'missed');
    expect(rows.singleWhere((row) => row.id == 'b').status, 'ringing');
  });

  test('correlation does not survive facade disposal or reattach', () async {
    final firstContainer = container();
    final first = firstContainer.read(callFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 1);
    const generation = '11111111-1111-4111-8111-111111111111';
    await first.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': generation},
      id: 'a',
      now: now,
    );
    firstContainer.dispose();
    final second = container().read(callFacadeProvider.notifier);
    final before = sent.length;
    await second.handleNativeEvent(
      {'state': 'MISSED', 'callGeneration': generation},
      id: 'unused',
      now: now,
    );
    expect((await second.loadRecent(limit: 10)).single.status, 'ringing');
    expect(sent, hasLength(before));
  });

  test('device reset blocks stale transition before history reload', () async {
    final ref = container();
    final facade = ref.read(callFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 1);
    const generation = '11111111-1111-4111-8111-111111111111';
    await facade.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': generation},
      id: 'reset-call',
      now: now,
    );
    final changed = Completer<void>();
    final release = Completer<void>();
    final db = await AppDatabase.instance.database;
    final history = LocalHistoryFacade(
      dao: SyncPersistenceDao.forDatabase(db),
      tokenStore: _NoTokens(),
      onChanged: () async {
        changed.complete();
        await release.future;
        await facade.load();
      },
    );
    final pending = history.resetForDevice();
    await changed.future;
    expect(await facade.loadRecent(limit: 10), isEmpty);
    expect(ref.read(callFacadeProvider), hasLength(1));
    final before = sent.length;
    try {
      await facade.handleNativeEvent(
        {
          'state': 'RINGING_UPDATE',
          'callGeneration': generation,
          'number': 'late',
        },
        id: 'unused',
        now: now,
      );
      await facade.handleNativeEvent(
        {'state': 'MISSED', 'callGeneration': generation},
        id: 'unused',
        now: now,
      );
      expect(sent, hasLength(before));
      expect(await facade.loadRecent(limit: 10), isEmpty);
    } finally {
      release.complete();
      await pending;
    }
  });

  test('history reset invalidates old native associations', () async {
    final facade = container().read(callFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 1);
    const a = '11111111-1111-4111-8111-111111111111';
    const b = '22222222-2222-4222-8222-222222222222';
    await facade.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': a},
      id: 'a',
      now: now,
    );
    await facade.removeAll();
    await facade.handleNativeEvent(
      {'state': 'RINGING', 'callGeneration': b},
      id: 'b',
      now: now,
    );
    final before = sent.length;
    await facade.handleNativeEvent(
      {'state': 'MISSED', 'callGeneration': a},
      id: 'unused',
      now: now,
    );
    final rows = await facade.loadRecent(limit: 10);
    expect(rows.single.id, 'b');
    expect(rows.single.status, 'ringing');
    expect(sent, hasLength(before));
  });

  test(
    'correlated late terminal updates A without changing active B',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      final now = DateTime.utc(2026, 1, 1);
      const a = '11111111-1111-4111-8111-111111111111';
      const b = '22222222-2222-4222-8222-222222222222';
      Future<void> event(String state, String? generation, String id) =>
          facade.handleNativeEvent(
            {'state': state, 'callGeneration': ?generation},
            id: id,
            now: now,
          );
      await event('RINGING', a, 'call-a');
      await event('RINGING', b, 'call-b');
      await event('MISSED', a, 'unused');
      var rows = await facade.loadRecent(limit: 10);
      expect(rows.singleWhere((row) => row.id == 'call-a').status, 'missed');
      expect(rows.singleWhere((row) => row.id == 'call-b').status, 'ringing');
      expect(sent.last.value['id'], 'call-a');
      await event('ANSWERED', b, 'unused');
      rows = await facade.loadRecent(limit: 10);
      expect(rows.singleWhere((row) => row.id == 'call-b').status, 'answered');
      expect(sent.last.value['id'], 'call-b');
    },
  );

  test(
    'unknown, malformed, evicted and tokenless events cannot alter token call',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      final now = DateTime.utc(2026, 1, 1);
      const a = '11111111-1111-4111-8111-111111111111';
      const b = '22222222-2222-4222-8222-222222222222';
      const c = '33333333-3333-4333-8333-333333333333';
      Future<void> event(String state, String? generation, String id) =>
          facade.handleNativeEvent(
            {'state': state, 'callGeneration': ?generation},
            id: id,
            now: now,
          );
      await event('RINGING', a, 'a');
      await event('RINGING', b, 'b');
      await event('RINGING', c, 'c');
      final before = sent.length;
      await event('MISSED', a, 'unused');
      await event('MISSED', 'malformed', 'unused');
      await event('MISSED', null, 'unused');
      await event('RINGING', c, 'duplicate');
      final rows = await facade.loadRecent(limit: 10);
      expect(rows, hasLength(3));
      expect(rows.every((row) => row.status == 'ringing'), isTrue);
      expect(sent, hasLength(before));
      await event('MISSED', b, 'unused');
      expect(
        (await facade.loadRecent(
          limit: 10,
        )).singleWhere((row) => row.id == 'b').status,
        'missed',
      );
    },
  );

  test(
    'upsert, status delivery, grouping, and cleanup persist together',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      await facade.load();

      await facade.add(call('one'));
      await facade.add(call('one', status: 'answered'));
      await facade.add(call('two', status: 'missed'));
      expect(facade.state, hasLength(2));
      expect(facade.state.every((event) => event.groupKey == 'Ada'), isTrue);

      await facade.updateStatus('two', 'ended');
      expect(
        facade.state.singleWhere((event) => event.id == 'two').status,
        'ended',
      );
      await facade.removeMany(['one', 'missing']);
      expect(facade.state.map((event) => event.id), ['two']);
      await facade.removeAll();
      expect(facade.state, isEmpty);
      expect(await facade.loadRecent(limit: 10), isEmpty);
    },
  );

  test(
    'outgoing call notifications preserve optional identity and rejection',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      await facade.load();

      expect(
        await facade.sendCallNotification(
          '+15550002',
          id: 'call-2',
          contactName: 'Grace',
        ),
        isTrue,
      );
      expect(await facade.sendCallRejected('call-2'), isTrue);

      expect(sent.map((entry) => entry.key), [
        'call_incoming',
        'call_rejected',
      ]);
      expect(sent.first.value, containsPair('contact_name', 'Grace'));
      expect(sent.last.value['id'], 'call-2');
    },
  );

  test(
    'out-of-order status is applied when its incoming call arrives',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();
      final message = MirrorMessage(
        type: MessageTypes.callIncoming,
        id: 'call-3',
        timestamp: now.millisecondsSinceEpoch,
        payload: '',
      );

      await facade.handleIncomingMessage(
        MessageTypes.callStatus,
        {'id': 'call-3', 'status': 'missed'},
        message,
        now,
      );
      expect(facade.state, isEmpty);
      await facade.handleIncomingMessage(
        MessageTypes.callIncoming,
        {
          'id': 'call-3',
          'number': '+15550003',
          'contact_name': 'Lin',
          'timestamp': now.millisecondsSinceEpoch,
        },
        message,
        now,
      );

      expect(facade.state.single.status, 'missed');
    },
  );

  test(
    'native lifecycle serializes ringing then terminal peer delivery',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();

      await facade.handleNativeEvent(
        {'state': 'RINGING', 'number': '+15550004', 'contactName': 'Mina'},
        id: 'call-4',
        now: now,
      );
      await facade.handleNativeEvent(
        {'state': 'MISSED', 'number': '+15550004'},
        id: 'ignored-by-active-id',
        now: now,
      );

      expect(facade.state.single.status, 'missed');
      expect(sent.map((entry) => entry.key), [
        MessageTypes.callIncoming,
        MessageTypes.callInfo,
        MessageTypes.callStatus,
      ]);
    },
  );

  test(
    'native caller enrichment and answered-to-ended lifecycle are queued',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();

      await facade.handleNativeEvent(
        {'state': 'RINGING', 'number': '+15550009'},
        id: 'native-call',
        now: now,
      );
      await facade.handleNativeEvent(
        {'state': 'RINGING_UPDATE', 'contactName': 'Resolved'},
        id: 'ignored',
        now: now,
      );
      await facade.handleNativeEvent(
        {'state': 'ANSWERED'},
        id: 'ignored',
        now: now,
      );
      await facade.handleNativeEvent(
        {'state': 'ENDED', 'number': '+15550999'},
        id: 'ignored',
        now: now,
      );

      expect(facade.state.single.status, 'ended');
      expect(facade.state.single.contactName, 'Resolved');
      expect(facade.state.single.number, '+15550999');
      expect(sent.map((entry) => entry.key), [
        MessageTypes.callIncoming,
        MessageTypes.callInfo,
        MessageTypes.callStatus,
        MessageTypes.callInfo,
        MessageTypes.callStatus,
      ]);
    },
  );

  test(
    'peer caller updates and rejects preserve a terminal user decision',
    () async {
      final facade = container().read(callFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();
      final message = MirrorMessage(
        type: MessageTypes.callIncoming,
        id: 'peer-call',
        timestamp: now.millisecondsSinceEpoch,
        payload: '',
      );
      await facade.handleIncomingMessage(
        MessageTypes.callIncoming,
        {'number': '+15550008', 'contact_name': 'Initial'},
        message,
        now,
      );
      await facade.handleIncomingMessage(
        MessageTypes.callInfo,
        {'id': 'peer-call', 'contact_name': 'Resolved'},
        message,
        now,
      );
      await facade.handleIncomingMessage(
        MessageTypes.callRejected,
        {'id': 'peer-call'},
        message,
        now,
      );
      await facade.handleIncomingMessage(
        MessageTypes.callStatus,
        {'id': 'peer-call', 'status': 'missed'},
        message,
        now,
      );
      await facade.handleIncomingMessage('unknown', const {}, message, now);

      expect(facade.state.single.contactName, 'Resolved');
      expect(facade.state.single.status, 'rejected');
    },
  );
}
