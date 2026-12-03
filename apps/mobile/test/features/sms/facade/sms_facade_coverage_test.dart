import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

MirrorMessage _message(String id) => MirrorMessage(
  type: 'test',
  id: id,
  timestamp: DateTime.now().millisecondsSinceEpoch,
  payload: '',
);

SmsMessage _sms(
  String id, {
  required String address,
  required String threadId,
  required DateTime timestamp,
}) => SmsMessage(
  id: id,
  threadId: threadId,
  address: address,
  contactName: '',
  body: id,
  encrypted: '',
  direction: 'incoming',
  status: 'received',
  timestamp: timestamp,
  createdAt: timestamp,
);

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
    tempDir = await Directory.systemTemp.createTemp('sms_facade_coverage');
    PathProviderPlatform.instance = _PathProvider(tempDir.path);
    sent = [];
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer container({
    bool isSource = false,
    Future<bool> Function(String, Map<String, dynamic>)? send,
  }) {
    final value = ProviderContainer(
      overrides: [
        smsFacadeProvider.overrideWith(
          (ref) => SmsFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => isSource,
            sendOrQueue: (type, payload) async {
              sent.add(MapEntry(type, payload));
              return send == null ? true : send(type, payload);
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

  test('native SMS persists before the single default LAN dispatch', () async {
    late SmsFacade facade;
    final now = DateTime.utc(2026, 1, 2);
    facade = container(
      send: (type, payload) async {
        expect((await facade.loadRecent(limit: 10)).single.id, 'native');
        return true;
      },
    ).read(smsFacadeProvider.notifier);
    await facade.handleNativeEvent(
      {'address': '123', 'contactName': 'A', 'body': 'hi', 'threadId': 't'},
      id: 'native',
      now: now,
    );
    expect(await facade.loadRecent(limit: 10), hasLength(1));
    expect(sent, hasLength(1));
    expect(sent.single.key, MessageTypes.smsIncoming);
    expect(sent.single.value, {
      'id': 'native',
      'address': '123',
      'contact_name': 'A',
      'body': 'hi',
      'thread_id': 't',
      'timestamp': now.millisecondsSinceEpoch,
    });
  });

  test('record-only seam holds dispatch and never falls back to LAN', () async {
    final facade = container().read(smsFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 2);
    final message = await facade.recordNativeEvent(
      {'body': 'held'},
      id: 'held',
      now: now,
    );
    expect(message.id, 'held');
    expect(message.body, 'held');
    expect((await facade.loadRecent(limit: 10)).single.id, 'held');
    expect(sent, isEmpty);
  });

  test('withdrawn native SMS selection records without LAN dispatch', () async {
    final facade = container().read(smsFacadeProvider.notifier);
    await facade.handleNativeEvent(
      {'body': 'held'},
      id: 'fenced',
      now: DateTime.utc(2026),
      beforeSend: () => false,
    );
    expect((await facade.loadRecent(limit: 10)).single.id, 'fenced');
    expect(sent, isEmpty);
  });

  test('missing guarded sender does not fall back to LAN', () async {
    final facade = container().read(smsFacadeProvider.notifier);
    await facade.handleNativeEvent(
      {'body': 'held'},
      id: 'missing-guard',
      now: DateTime.utc(2026),
      beforeSend: () => true,
    );
    expect((await facade.loadRecent(limit: 10)).single.id, 'missing-guard');
    expect(sent, isEmpty);
  });

  test('LAN dispatch failure preserves history and retry upserts', () async {
    var attempts = 0;
    final facade = container(
      send: (_, _) async {
        if (++attempts == 1) throw StateError('offline');
        return true;
      },
    ).read(smsFacadeProvider.notifier);
    final now = DateTime.utc(2026, 1, 2);
    Future<void> event() =>
        facade.handleNativeEvent({'body': 'hello'}, id: 'same', now: now);
    await expectLater(event(), throwsStateError);
    expect((await facade.loadRecent(limit: 10)).single.id, 'same');
    await event();
    expect(await facade.loadRecent(limit: 10), hasLength(1));
    expect(sent, hasLength(2));
    expect(sent.first.value, sent.last.value);
  });

  test(
    'reply delivery, status acknowledgement, and thread cleanup are durable',
    () async {
      final facade = container().read(smsFacadeProvider.notifier);
      await facade.load();
      await facade.load();

      expect(
        await facade.sendReplySms(
          '+15550003',
          'hello',
          id: 'reply',
          threadId: 'thread-1',
        ),
        isTrue,
      );
      expect(facade.state.single.status, 'pending');
      expect(sent.single.key, MessageTypes.smsOutgoing);

      await facade.handleIncomingMessage(
        MessageTypes.smsStatus,
        {'id': 'reply', 'status': 'sent'},
        _message('status'),
        DateTime.now(),
      );
      expect(facade.state.single.status, 'sent');
      await facade.removeThread('+15550003');
      expect(facade.state, isEmpty);
      expect(
        await facade.loadRecentByThread(threadId: 'thread-1', limit: 10),
        isEmpty,
      );
    },
  );

  test(
    'stale outgoing pending messages fail while incoming messages remain',
    () async {
      final facade = container().read(smsFacadeProvider.notifier);
      final old = DateTime.now().subtract(const Duration(hours: 2));
      await facade.add(
        SmsMessage(
          id: 'pending',
          threadId: 'thread',
          address: '+15550004',
          contactName: '',
          body: 'out',
          encrypted: '',
          direction: 'outgoing',
          status: 'pending',
          timestamp: old,
          createdAt: old,
        ),
      );
      await facade.add(
        SmsMessage(
          id: 'incoming',
          threadId: 'thread',
          address: '+15550004',
          contactName: '',
          body: 'in',
          encrypted: '',
          direction: 'incoming',
          status: 'pending',
          timestamp: old,
          createdAt: old,
        ),
      );

      await facade.failStalePending(const Duration(minutes: 1));
      expect(
        facade.state.singleWhere((message) => message.id == 'pending').status,
        'failed',
      );
      expect(
        facade.state.singleWhere((message) => message.id == 'incoming').status,
        'pending',
      );
    },
  );

  test(
    'incoming peer SMS persists, notifies, and native SMS is forwarded',
    () async {
      final facade = container().read(smsFacadeProvider.notifier);
      final now = DateTime.now();
      await facade.handleIncomingMessage(
        MessageTypes.smsIncoming,
        {
          'id': 'peer-message',
          'address': '+15550005',
          'contact_name': 'Ada',
          'body': 'from peer',
          'thread_id': 'thread-peer',
          'timestamp': now.millisecondsSinceEpoch,
        },
        _message('transport'),
        now,
      );
      expect(facade.state.single.status, 'received');

      await facade.handleNativeEvent(
        {
          'address': '+15550006',
          'contactName': 'Lin',
          'body': 'from source',
          'threadId': 'thread-source',
        },
        id: 'native-message',
        now: now,
      );
      expect(facade.state, hasLength(2));
      expect(sent.last.key, MessageTypes.smsIncoming);
      expect(sent.last.value['thread_id'], 'thread-source');
    },
  );

  test(
    'non-source ignores peer outgoing delivery and unknown message types',
    () async {
      final facade = container().read(smsFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();

      await facade.handleIncomingMessage(
        MessageTypes.smsOutgoing,
        {'id': 'outgoing', 'address': '+15550007', 'body': 'do not send'},
        _message('outgoing'),
        now,
      );
      await facade.handleIncomingMessage(
        'unknown',
        const {},
        _message('other'),
        now,
      );

      expect(facade.state, isEmpty);
      expect(sent, isEmpty);
    },
  );

  test(
    'source acknowledges peer sends after local send success or failure',
    () async {
      final channel = const MethodChannel(
        'io.github.yildizib.mirrorline/telephony',
      );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final facade = container(isSource: true).read(smsFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => null);
      await facade.handleIncomingMessage(
        MessageTypes.smsOutgoing,
        {
          'id': 'sent-by-source',
          'address': '+15550010',
          'body': 'deliver',
          'thread_id': 'thread',
        },
        _message('transport-sent'),
        now,
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => throw PlatformException(code: 'denied'),
          );
      await facade.handleIncomingMessage(
        MessageTypes.smsOutgoing,
        {'id': 'failed-by-source', 'address': '+15550011', 'body': 'fail'},
        _message('transport-failed'),
        now,
      );
      expect(
        facade.state.map((message) => message.status),
        containsAll(['sent', 'failed']),
      );
      expect(
        sent
            .where((entry) => entry.key == MessageTypes.smsStatus)
            .map((entry) => entry.value['status']),
        ['sent', 'failed'],
      );
    },
  );

  test(
    'address and thread pagination coexist with selective and full clearing',
    () async {
      final facade = container().read(smsFacadeProvider.notifier);
      await facade.load();
      final base = DateTime.utc(2026, 1, 1);
      await facade.add(
        _sms(
          'old',
          address: '+15550012',
          threadId: 'thread-a',
          timestamp: base,
        ),
      );
      await facade.add(
        _sms(
          'middle',
          address: '+15550012',
          threadId: 'thread-a',
          timestamp: base.add(const Duration(minutes: 1)),
        ),
      );
      await facade.add(
        _sms(
          'other',
          address: '+15550013',
          threadId: 'thread-b',
          timestamp: base.add(const Duration(minutes: 2)),
        ),
      );

      expect(
        (await facade.loadRecentByAddress(
          address: '+15550012',
          limit: 1,
        )).single.id,
        'middle',
      );
      expect(
        (await facade.loadOlderByAddress(
          address: '+15550012',
          limit: 1,
          offset: 1,
        )).single.id,
        'old',
      );
      expect(
        (await facade.loadOlderByThread(
          threadId: 'thread-a',
          limit: 1,
          offset: 1,
        )).single.id,
        'old',
      );

      await facade.remove('middle');
      await facade.removeMany(['old', 'old']);
      await facade.removeThread('+15559999');
      expect(facade.state.map((message) => message.id), ['other']);
      await facade.removeAll();
      expect(facade.state, isEmpty);
    },
  );
}
