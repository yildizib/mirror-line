import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/features/calls/ui_service/call_group_provider.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_group_provider.dart';
import 'package:mirrorline/features/sms/ui_service/sms_thread_provider.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _historyTokens = AccountTokenSet(
  accessToken: 'access',
  refreshToken: 'refresh',
  userId: '11111111-1111-4111-8111-111111111111',
  deviceId: '22222222-2222-4222-8222-222222222222',
);

class _HistoryTokenStore implements AccountTokenStore {
  @override
  Future<AccountTokenSet?> read() async => _historyTokens;
  @override
  Future<void> write(AccountTokenSet tokens) async {}
  @override
  Future<void> clear() async {}
}

class _HistoryAccount implements AccountSessionFacade {
  @override
  final AccountTokenStore tokenStore = _HistoryTokenStore();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePathProviderPlatform extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProviderPlatform(this._path);
  final String _path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _path;
}

class _FailingCalls extends CallFacade {
  _FailingCalls(Ref ref)
    : super(
        ref: ref,
        logger: Logger(),
        isSource: () => false,
        sendOrQueue: (type, payload) async => true,
        notify:
            ({required id, required title, required body, payload}) async {},
      );
  int? failOffset;
  Completer<void>? hold;
  final offsets = <int>[];

  @override
  Future<List<CallEvent>> loadOlder({
    required int limit,
    required int offset,
    DateTime? before,
  }) async {
    offsets.add(offset);
    if (offset == failOffset) throw StateError('injected read failure');
    await hold?.future;
    return super.loadOlder(limit: limit, offset: offset, before: before);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp(
      'mirrorline_home_feed_test',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer buildContainer({
    bool failingCalls = false,
    bool scopedHistory = false,
  }) {
    final container = ProviderContainer(
      overrides: [
        if (scopedHistory)
          accountSessionFacadeProvider.overrideWithValue(_HistoryAccount()),
        callFacadeProvider.overrideWith((ref) {
          if (failingCalls) return _FailingCalls(ref);
          return CallFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => false,
            sendOrQueue: (type, payload) async => true,
            notify:
                ({
                  required int id,
                  required String title,
                  required String body,
                  NotificationPayload? payload,
                }) async {},
          );
        }),
        smsFacadeProvider.overrideWith((ref) {
          return SmsFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => false,
            sendOrQueue: (type, payload) async => true,
            notify:
                ({
                  required int id,
                  required String title,
                  required String body,
                  NotificationPayload? payload,
                }) async {},
          );
        }),
        notificationFacadeProvider.overrideWith((ref) {
          return NotificationFacade(
            ref: ref,
            logger: Logger(),
            sendOrQueue: (type, payload) async => true,
            notify:
                ({
                  required int id,
                  required String title,
                  required String body,
                  NotificationPayload? payload,
                }) async {},
          );
        }),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  CallEvent makeCall(String id, DateTime ts) => CallEvent(
    id: id,
    direction: 'incoming',
    number: '+111',
    contactName: 'Alice',
    timestamp: ts,
    encrypted: '',
    status: 'missed',
    createdAt: ts,
  );

  SmsMessage makeSms(String id, DateTime ts) => SmsMessage(
    id: id,
    threadId: 't1',
    address: '+222',
    contactName: 'Bob',
    body: 'hi',
    encrypted: '',
    direction: 'incoming',
    status: 'received',
    timestamp: ts,
    createdAt: ts,
  );

  NotificationEvent makeNotif(String id, DateTime ts) => NotificationEvent(
    id: id,
    nativeId: id,
    packageName: 'com.app',
    appName: 'App',
    title: 'Title',
    text: 'Body',
    encrypted: '',
    timestamp: ts,
    createdAt: ts,
  );

  test('loadInitial merges 3 sources by timestamp DESC', () async {
    final container = buildContainer();
    final callFacade = container.read(callFacadeProvider.notifier);
    final smsFacade = container.read(smsFacadeProvider.notifier);
    final notifFacade = container.read(notificationFacadeProvider.notifier);
    await callFacade.load();
    await smsFacade.load();
    await notifFacade.load();

    final now = DateTime.now();
    await callFacade.add(
      makeCall('c1', now.subtract(const Duration(hours: 1))),
    );
    await smsFacade.add(makeSms('s1', now.subtract(const Duration(hours: 2))));
    await notifFacade.add(
      makeNotif('n1', now.subtract(const Duration(hours: 3))),
    );

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    final state = container.read(homeFeedPaginatedProvider);

    expect(state.items.length, 3);
    expect(state.items[0].timestamp.isAfter(state.items[1].timestamp), isTrue);
    expect(state.items[1].timestamp.isAfter(state.items[2].timestamp), isTrue);
  });

  test(
    'type filter reads older selected records beyond the merged first page',
    () async {
      final container = buildContainer();
      final calls = container.read(callFacadeProvider.notifier);
      final sms = container.read(smsFacadeProvider.notifier);
      await calls.load();
      await sms.load();
      final now = DateTime.utc(2026);
      for (var i = 0; i < 30; i++) {
        await calls.add(
          makeCall('call-$i', now.subtract(Duration(minutes: i))),
        );
      }
      await sms.add(
        makeSms('older-sms', now.subtract(const Duration(days: 1))),
      );
      container.read(homeFeedFilterProvider.notifier).state =
          HomeFeedFilter.sms;
      final feed = container.read(homeFeedPaginatedProvider.notifier);
      await feed.loadInitial();
      expect(container.read(homeFeedPaginatedProvider).items.map((e) => e.id), [
        'older-sms',
      ]);
      expect(container.read(homeFeedPaginatedProvider).hasReachedEnd, isTrue);
    },
  );

  test('switching filters discards an older in-flight page', () async {
    final container = buildContainer(failingCalls: true);
    final calls = container.read(callFacadeProvider.notifier) as _FailingCalls;
    await calls.load();
    final sms = container.read(smsFacadeProvider.notifier);
    await sms.load();
    await sms.add(makeSms('new-filter-sms', DateTime.utc(2026)));
    calls.hold = Completer<void>();
    final old = container.read(homeFeedPaginatedProvider.notifier);
    final pending = old.loadInitial();
    await Future<void>.delayed(Duration.zero);
    container.read(homeFeedFilterProvider.notifier).state = HomeFeedFilter.sms;
    final current = container.read(homeFeedPaginatedProvider.notifier);
    await current.loadInitial();
    expect(
      container.read(homeFeedPaginatedProvider).items.map((item) => item.id),
      ['new-filter-sms'],
    );
    calls.hold!.complete();
    await pending;
    expect(
      container.read(homeFeedPaginatedProvider).items.map((item) => item.id),
      ['new-filter-sms'],
    );
    expect(container.read(homeFeedPaginatedProvider).hasLoadedInitial, isTrue);
  });

  test(
    'failed continuation retries the same boundary and refresh retains rows',
    () async {
      final container = buildContainer(failingCalls: true);
      final calls =
          container.read(callFacadeProvider.notifier) as _FailingCalls;
      await calls.load();
      final newest = DateTime.utc(2026);
      for (var i = 0; i < 60; i++) {
        await calls.add(
          makeCall('call-$i', newest.subtract(Duration(minutes: i))),
        );
      }
      final notifier = container.read(homeFeedPaginatedProvider.notifier);
      await notifier.loadInitial();
      final first = container
          .read(homeFeedPaginatedProvider)
          .items
          .map((e) => e.id)
          .toList();
      expect(first.length, 25);
      calls.failOffset = 25;
      await notifier.loadMore();
      var state = container.read(homeFeedPaginatedProvider);
      expect(state.hasError, isTrue);
      expect(state.items.map((e) => e.id), first);
      expect(state.hasReachedEnd, isFalse);
      calls.failOffset = null;
      await notifier.retry();
      state = container.read(homeFeedPaginatedProvider);
      expect(state.hasError, isFalse);
      expect(state.items.map((e) => e.id), [
        for (var i = 0; i < 50; i++) 'call-$i',
      ]);
      expect(calls.offsets.where((offset) => offset == 25).length, 2);
      calls.failOffset = 0;
      await notifier.refresh();
      state = container.read(homeFeedPaginatedProvider);
      expect(state.hasError, isTrue);
      expect(state.items.length, 50);
      calls.failOffset = null;
      await notifier.retry();
      state = container.read(homeFeedPaginatedProvider);
      expect(state.hasError, isFalse);
      expect(state.items.map((e) => e.id), [
        for (var i = 0; i < 50; i++) 'call-$i',
      ]);
      await notifier.loadMore();
      expect(container.read(homeFeedPaginatedProvider).items.length, 60);
    },
  );

  test(
    'overlapping load is suppressed and disposal fences completion',
    () async {
      final container = buildContainer(failingCalls: true);
      final calls =
          container.read(callFacadeProvider.notifier) as _FailingCalls;
      await calls.load();
      calls.hold = Completer<void>();
      final notifier = container.read(homeFeedPaginatedProvider.notifier);
      final pending = notifier.loadInitial();
      await Future<void>.delayed(Duration.zero);
      await notifier.loadMore();
      expect(calls.offsets, [0]);
      container.dispose();
      calls.hold!.complete();
      await pending;
    },
  );

  test('loadMore appends older items from all 3 sources', () async {
    final container = buildContainer();
    final callFacade = container.read(callFacadeProvider.notifier);
    final smsFacade = container.read(smsFacadeProvider.notifier);
    final notifFacade = container.read(notificationFacadeProvider.notifier);
    await callFacade.load();
    await smsFacade.load();
    await notifFacade.load();

    final now = DateTime.now();
    for (var i = 0; i < 30; i++) {
      await callFacade.add(
        makeCall('c$i', now.subtract(Duration(hours: i + 1))),
      );
      await smsFacade.add(makeSms('s$i', now.subtract(Duration(hours: i + 2))));
      await notifFacade.add(
        makeNotif('n$i', now.subtract(Duration(hours: i + 3))),
      );
    }

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    var state = container.read(homeFeedPaginatedProvider);
    final initialCount = state.items.length;
    expect(initialCount, lessThanOrEqualTo(25));

    await notifier.loadMore();
    state = container.read(homeFeedPaginatedProvider);
    expect(state.items.length, greaterThan(initialCount));
  });

  test('interleaved uneven sources survive every global page', () async {
    final container = buildContainer();
    final calls = container.read(callFacadeProvider.notifier);
    final sms = container.read(smsFacadeProvider.notifier);
    final notifications = container.read(notificationFacadeProvider.notifier);
    await Future.wait([calls.load(), sms.load(), notifications.load()]);
    final newest = DateTime.utc(2026, 1, 1);
    final expected = <String>[];
    for (var i = 0; i < 120; i++) {
      final timestamp = newest.subtract(Duration(minutes: i));
      final id = 'item-$i';
      if (i % 3 == 0) {
        await calls.add(makeCall(id, timestamp));
        expected.add('CallFeedItem:$id');
      } else if (i % 3 == 1 && i < 61) {
        await sms.add(makeSms(id, timestamp));
        expected.add('SmsFeedItem:$id');
      } else if (i % 3 == 2) {
        await notifications.add(makeNotif(id, timestamp));
        expected.add('NotificationFeedItem:$id');
      }
    }

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    var state = container.read(homeFeedPaginatedProvider);
    var pages = 1;
    while (!state.hasReachedEnd && pages < 10) {
      expect(state.items.length, lessThan(expected.length));
      final before = state.items.length;
      await notifier.loadMore();
      state = container.read(homeFeedPaginatedProvider);
      expect(state.items.length, greaterThan(before));
      pages++;
    }
    expect(pages, greaterThan(2));
    expect(state.hasReachedEnd, isTrue);
    final actual = state.items.map((item) => '${item.runtimeType}:${item.id}');
    expect(actual, expected);
    expect(actual.toSet().length, expected.length);
  });

  test(
    'same timestamps and IDs across types remain stable across pages',
    () async {
      final container = buildContainer();
      final calls = container.read(callFacadeProvider.notifier);
      final sms = container.read(smsFacadeProvider.notifier);
      final notifications = container.read(notificationFacadeProvider.notifier);
      await Future.wait([calls.load(), sms.load(), notifications.load()]);
      final timestamp = DateTime.utc(2026, 1, 1);
      for (var i = 0; i < 30; i++) {
        final id = 'shared-$i';
        await calls.add(makeCall(id, timestamp));
        await sms.add(makeSms(id, timestamp));
        await notifications.add(makeNotif(id, timestamp));
      }
      final notifier = container.read(homeFeedPaginatedProvider.notifier);
      Future<List<String>> allPages() async {
        await notifier.refresh();
        var state = container.read(homeFeedPaginatedProvider);
        var attempts = 0;
        while (!state.hasReachedEnd && attempts++ < 10) {
          await notifier.loadMore();
          state = container.read(homeFeedPaginatedProvider);
        }
        expect(state.hasReachedEnd, isTrue);
        return state.items
            .map((item) => '${item.runtimeType}:${item.id}')
            .toList();
      }

      final first = await allPages();
      final second = await allPages();
      expect(first.length, 90);
      expect(first.toSet().length, 90);
      expect(second, first);
    },
  );

  test('hasReachedEnd when all sources exhausted', () async {
    final container = buildContainer();
    final callFacade = container.read(callFacadeProvider.notifier);
    final smsFacade = container.read(smsFacadeProvider.notifier);
    final notifFacade = container.read(notificationFacadeProvider.notifier);
    await callFacade.load();
    await smsFacade.load();
    await notifFacade.load();

    final now = DateTime.now();
    await callFacade.add(
      makeCall('c1', now.subtract(const Duration(hours: 1))),
    );
    await smsFacade.add(makeSms('s1', now.subtract(const Duration(hours: 2))));
    await notifFacade.add(
      makeNotif('n1', now.subtract(const Duration(hours: 3))),
    );

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    final state = container.read(homeFeedPaginatedProvider);

    expect(state.hasReachedEnd, isTrue);
  });

  test('refresh removes deleted calls from Home', () async {
    final container = buildContainer();
    final calls = container.read(callFacadeProvider.notifier);
    await calls.load();
    await calls.add(makeCall('deleted-call', DateTime.now()));

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    await calls.remove('deleted-call');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await notifier.refresh();

    expect(container.read(homeFeedPaginatedProvider).items, isEmpty);
  });

  test(
    'scoped history sweep refreshes owned notifications and preserves legacy views',
    () async {
      final container = buildContainer(scopedHistory: true);
      final calls = container.read(callFacadeProvider.notifier);
      final sms = container.read(smsFacadeProvider.notifier);
      final notifications = container.read(notificationFacadeProvider.notifier);
      await Future.wait([calls.load(), sms.load(), notifications.load()]);
      final old = DateTime.now().subtract(const Duration(days: 45));
      final recent = DateTime.now();
      for (var i = 0; i < 30; i++) {
        await sms.add(makeSms('old-sms-$i', old));
      }
      await calls.add(makeCall('old-call', old));
      await notifications.add(makeNotif('legacy-notification', old));
      await sms.add(makeSms('recent-sms', recent));
      await calls.add(makeCall('recent-call', recent));
      final dao = NotificationEventDao();
      final db = await AppDatabase.instance.database;
      for (final event in [
        makeNotif('owned-old', old),
        makeNotif('owned-recent', recent),
      ]) {
        await db.insert('notification_event', {
          ...await dao.encryptForStorage(event),
          'owner_user_id': _historyTokens.userId,
          'owner_device_id': _historyTokens.deviceId,
        });
      }
      await notifications.load();
      final subscriptions = [
        container.listen(homeFeedPaginatedProvider, (_, _) {}),
        container.listen(callGroupsPaginatedProvider, (_, _) {}),
        container.listen(smsThreadsPaginatedProvider, (_, _) {}),
        container.listen(notificationGroupsPaginatedProvider, (_, _) {}),
        container.listen(smsThreadDetailPaginatedProvider('+222'), (_, _) {}),
      ];
      addTearDown(() {
        for (final subscription in subscriptions) {
          subscription.close();
        }
      });
      final detail = container.read(
        smsThreadDetailPaginatedProvider('+222').notifier,
      );
      await detail.loadInitial();
      await container
          .read(smsThreadDetailPaginatedProvider('+222').notifier)
          .loadOlder();
      expect(
        container.read(smsThreadDetailPaginatedProvider('+222')).items,
        hasLength(31),
      );
      await container.read(localHistoryFacadeProvider).sweep();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await container
          .read(smsThreadDetailPaginatedProvider('+222').notifier)
          .loadOlder();
      expect(
        container.read(smsThreadDetailPaginatedProvider('+222')).items,
        hasLength(31),
      );
      expect(
        container.read(callFacadeProvider).map((e) => e.id),
        contains('old-call'),
      );
      expect(
        container
            .read(callGroupsPaginatedProvider)
            .items
            .expand((g) => g.calls)
            .map((e) => e.id),
        contains('recent-call'),
      );
      expect(
        container.read(notificationFacadeProvider).map((e) => e.id),
        containsAll(['legacy-notification', 'owned-recent']),
      );
      expect(
        container.read(notificationFacadeProvider).map((e) => e.id),
        isNot(contains('owned-old')),
      );
      final afterSweep = container
          .read(notificationGroupsPaginatedProvider)
          .items
          .expand((g) => g.events)
          .map((e) => e.id)
          .toSet();
      expect(afterSweep, contains('owned-recent'));
      expect(afterSweep, isNot(contains('owned-old')));
      expect(
        container.read(homeFeedPaginatedProvider).items.map((e) => e.id),
        contains('owned-recent'),
      );
      await container.read(localHistoryFacadeProvider).clear();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await container
          .read(smsThreadDetailPaginatedProvider('+222').notifier)
          .loadOlder();
      expect(
        container.read(smsThreadDetailPaginatedProvider('+222')).items,
        hasLength(31),
      );
      expect(
        container.read(notificationFacadeProvider).map((e) => e.id),
        contains('legacy-notification'),
      );
      final afterClear = container
          .read(notificationGroupsPaginatedProvider)
          .items
          .expand((g) => g.events)
          .map((e) => e.id)
          .toSet();
      expect(afterClear, isNot(contains('owned-recent')));
      expect(
        container.read(homeFeedPaginatedProvider).items.map((e) => e.id),
        isNot(contains('owned-recent')),
      );
    },
  );

  test('refresh removes deleted SMS messages from Home', () async {
    final container = buildContainer();
    final sms = container.read(smsFacadeProvider.notifier);
    await sms.load();
    await sms.add(makeSms('deleted-sms', DateTime.now()));

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    await sms.remove('deleted-sms');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await notifier.refresh();

    expect(container.read(homeFeedPaginatedProvider).items, isEmpty);
  });

  test('refresh removes deleted notifications from Home', () async {
    final container = buildContainer();
    final notifications = container.read(notificationFacadeProvider.notifier);
    await notifications.load();
    await notifications.add(makeNotif('deleted-notification', DateTime.now()));

    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    await notifications.removeMany(['deleted-notification']);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await notifier.refresh();

    expect(container.read(homeFeedPaginatedProvider).items, isEmpty);
  });
  test('all three source changes automatically refresh Home', () async {
    final container = buildContainer();
    final calls = container.read(callFacadeProvider.notifier);
    final sms = container.read(smsFacadeProvider.notifier);
    final notifications = container.read(notificationFacadeProvider.notifier);
    await Future.wait([calls.load(), sms.load(), notifications.load()]);
    final subscription = container.listen(homeFeedPaginatedProvider, (_, _) {});
    addTearDown(subscription.close);
    final notifier = container.read(homeFeedPaginatedProvider.notifier);
    await notifier.loadInitial();
    final now = DateTime.utc(2026);
    await calls.add(makeCall('auto-call', now));
    await sms.add(
      makeSms('auto-sms', now.subtract(const Duration(seconds: 1))),
    );
    await notifications.add(
      makeNotif('auto-notification', now.subtract(const Duration(seconds: 2))),
    );
    for (var i = 0; i < 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final ids = container
          .read(homeFeedPaginatedProvider)
          .items
          .map((item) => item.id)
          .toSet();
      if (ids.containsAll({'auto-call', 'auto-sms', 'auto-notification'})) {
        return;
      }
    }
    fail('Home did not refresh all three source updates');
  });
}
