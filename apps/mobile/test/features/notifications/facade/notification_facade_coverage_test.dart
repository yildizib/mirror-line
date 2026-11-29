import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late List<MapEntry<String, Map<String, dynamic>>> sent;
  late List<NotificationPayload?> notifications;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'watched_packages_migrated': true});
    tempDir = await Directory.systemTemp.createTemp('notification_coverage');
    PathProviderPlatform.instance = _PathProvider(tempDir.path);
    sent = [];
    notifications = [];
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer container() {
    final value = ProviderContainer(
      overrides: [
        notificationFacadeProvider.overrideWith(
          (ref) => NotificationFacade(
            ref: ref,
            logger: Logger(),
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
                }) async {
                  notifications.add(payload);
                },
          ),
        ),
      ],
    );
    addTearDown(value.dispose);
    return value;
  }

  test(
    'peer delivery groups by package, notifies, and cleans native identity',
    () async {
      final facade = container().read(notificationFacadeProvider.notifier);
      await facade.load();
      await facade.load();
      final now = DateTime.now();

      await facade.handleIncomingMessage(
        MessageTypes.notificationMirrored,
        {
          'nativeId': 'native-1',
          'packageName': 'com.example.chat',
          'appName': 'Chat',
          'title': 'Ada',
          'text': 'hello',
          'timestamp': now.millisecondsSinceEpoch,
        },
        _message('transport-1'),
        now,
      );
      expect(facade.state.single.groupKey, 'com.example.chat');
      expect(notifications.single!.type, 'mirrored_notification');

      await facade.removeByNativeId('com.example.chat', 'native-1');
      expect(facade.state, isEmpty);
      expect(await facade.loadRecent(limit: 10), isEmpty);
    },
  );

  test(
    'diagnostic send does not persist and legacy peer removal keeps state',
    () async {
      final facade = container().read(notificationFacadeProvider.notifier);
      await facade.load();
      expect(
        await facade.sendTestNotification(
          appName: 'Diagnostics',
          title: 'Test',
          text: 'body',
        ),
        isTrue,
      );
      expect(sent.single.key, MessageTypes.notificationMirrored);
      expect(facade.state, isEmpty);

      await facade.handleIncomingMessage(
        MessageTypes.notificationRemoved,
        const {},
        _message('legacy-removal'),
        DateTime.now(),
      );
      expect(facade.state, isEmpty);
    },
  );

  test('native filtering honors self and watched-app lifecycle', () async {
    final value = container();
    final facade = value.read(notificationFacadeProvider.notifier);
    final watched = value.read(watchedAppsProvider.notifier);
    await facade.load();
    await watched.load();
    final now = DateTime.now();

    await facade.handleNativeEvent(
      {'packageName': 'io.github.yildizib.mirrorline'},
      id: 'self',
      now: now,
    );
    await watched.setWatched('com.example.mail', true);
    await facade.handleNativeEvent(
      {
        'packageName': 'com.example.mail',
        'appName': 'Mail',
        'title': 'Inbox',
        'text': 'One new message',
        'id': 'mail-native',
      },
      id: 'mail-event',
      now: now,
    );

    expect(facade.state.single.nativeId, 'mail-native');
    expect(sent.single.key, MessageTypes.notificationMirrored);
  });

  test(
    'bulk removal and default peer fields keep durable state coherent',
    () async {
      final facade = container().read(notificationFacadeProvider.notifier);
      await facade.load();
      final now = DateTime.now();
      final message = _message('transport-default');
      await facade.handleIncomingMessage(
        MessageTypes.notificationMirrored,
        const {},
        message,
        now,
      );
      await facade.handleIncomingMessage(
        MessageTypes.notificationMirrored,
        {'nativeId': 'second', 'packageName': 'com.example.second'},
        message,
        now,
      );
      expect(facade.state, hasLength(2));
      expect(facade.state.first.packageName, 'com.example.second');

      await facade.removeMany(facade.state.map((event) => event.id));
      expect(facade.state, isEmpty);
      await facade.handleNativeRemoval(const {});
    },
  );
}
