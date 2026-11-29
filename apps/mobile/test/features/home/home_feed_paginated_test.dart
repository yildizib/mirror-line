import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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

class _FakePathProviderPlatform extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProviderPlatform(this._path);
  final String _path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _path;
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

  ProviderContainer buildContainer() {
    final container = ProviderContainer(
      overrides: [
        callFacadeProvider.overrideWith((ref) {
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
    'history sweep resets every active history view and SMS conversation',
    () async {
      final container = buildContainer();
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
      await notifications.add(makeNotif('old-notification', old));
      await sms.add(makeSms('recent-sms', recent));
      await calls.add(makeCall('recent-call', recent));
      await notifications.add(makeNotif('recent-notification', recent));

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
      await detail.loadOlder();
      expect(
        container.read(smsThreadDetailPaginatedProvider('+222')).items.length,
        31,
      );

      await container.read(localHistoryFacadeProvider).sweep();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        container
            .read(smsThreadDetailPaginatedProvider('+222'))
            .items
            .map((m) => m.id),
        ['recent-sms'],
      );
      expect(
        container
            .read(smsThreadsPaginatedProvider)
            .items
            .expand((g) => g.messages)
            .map((m) => m.id),
        ['recent-sms'],
      );
      expect(
        container
            .read(callGroupsPaginatedProvider)
            .items
            .expand((g) => g.calls)
            .map((e) => e.id),
        ['recent-call'],
      );
      expect(
        container
            .read(notificationGroupsPaginatedProvider)
            .items
            .expand((g) => g.events)
            .map((e) => e.id),
        ['recent-notification'],
      );
      expect(
        container
            .read(homeFeedPaginatedProvider)
            .items
            .map((e) => e.id)
            .toSet(),
        {'recent-call', 'recent-sms', 'recent-notification'},
      );

      await container.read(localHistoryFacadeProvider).clear();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        container.read(smsThreadDetailPaginatedProvider('+222')).items,
        isEmpty,
      );
      expect(container.read(smsThreadsPaginatedProvider).items, isEmpty);
      expect(container.read(callGroupsPaginatedProvider).items, isEmpty);
      expect(
        container.read(notificationGroupsPaginatedProvider).items,
        isEmpty,
      );
      expect(container.read(homeFeedPaginatedProvider).items, isEmpty);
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
}
