// AppDatabase resolves its file path via path_provider and
// WatchedAppsNotifier persists via shared_preferences -- both need a
// platform implementation even in plain `flutter_test` unit tests, faked
// here the same way known_network_dao_test.dart fakes path_provider and
// database_migration_test.dart fakes sqflite via sqflite_common_ffi.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OwnerTokens implements AccountTokenStore {
  AccountTokenSet? value;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class _OwnerAccount implements AccountSessionFacade {
  _OwnerAccount(this.tokenStore);
  @override
  final _OwnerTokens tokenStore;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp(
      'mirrorline_notification_facade_test',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    SharedPreferences.setMockInitialValues({
      'watched_packages_migrated': true,
      'watched_packages': <String>[],
    });
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer buildContainer(
    List<MapEntry<String, Map<String, dynamic>>> sent,
  ) {
    final container = ProviderContainer(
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
                  required id,
                  required title,
                  required body,
                  payload,
                }) async {},
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'selected relay callback replaces legacy send even when it fails',
    () async {
      final sent = <MapEntry<String, Map<String, dynamic>>>[];
      final container = buildContainer(sent);
      final facade = container.read(notificationFacadeProvider.notifier);
      final watched = container.read(watchedAppsProvider.notifier);
      await facade.load();
      await watched.load();
      expect(await watched.setWatched('test.package', true), isTrue);
      var relayed = 0;
      final data = <String, Object?>{
        'packageName': 'test.package',
        'appName': 'Test',
        'title': 'Private',
        'text': 'Body',
        'timestamp': 123,
        'id': 'native',
      };
      await expectLater(
        facade.handleNativeEvent(
          data,
          id: 'event',
          now: DateTime.utc(2026),
          encryptedRelay: (_) async {
            relayed++;
            throw StateError('offline');
          },
        ),
        throwsStateError,
      );
      expect(relayed, 1);
      expect(sent, isEmpty);
    },
  );

  test(
    'account switch isolates owned history, pagination and deletion',
    () async {
      const a = AccountTokenSet(
        accessToken: 'a',
        refreshToken: 'ra',
        userId: 'user-a',
        deviceId: 'device-a',
      );
      const b = AccountTokenSet(
        accessToken: 'b',
        refreshToken: 'rb',
        userId: 'user-b',
        deviceId: 'device-b',
      );
      final tokens = _OwnerTokens()..value = a;
      final dao = NotificationEventDao();
      final event = NotificationEvent(
        id: 'owned-id',
        nativeId: 'native',
        packageName: 'test.app',
        appName: 'Test',
        title: 'private',
        text: 'body',
        encrypted: '',
        timestamp: DateTime.utc(2026),
        createdAt: DateTime.utc(2026),
      );
      final values = await dao.encryptForStorage(event);
      final db = await AppDatabase.instance.database;
      await db.insert('notification_event', {
        ...values,
        'owner_user_id': a.userId,
        'owner_device_id': a.deviceId,
      });
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(_OwnerAccount(tokens)),
          notificationFacadeProvider.overrideWith(
            (ref) => NotificationFacade(
              ref: ref,
              logger: Logger(),
              sendOrQueue: (_, _) async => true,
              notify:
                  ({
                    required id,
                    required title,
                    required body,
                    payload,
                  }) async {},
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      var facade = container.read(notificationFacadeProvider.notifier);
      await facade.load();
      expect(
        container.read(notificationFacadeProvider).single.title,
        'private',
      );
      expect(await facade.loadRecent(limit: 10), hasLength(1));
      final watched = container.read(watchedAppsProvider.notifier);
      await watched.load();
      expect(await watched.setWatched('test.app', true), isTrue);
      var relayed = 0;
      await facade.handleNativeEvent(
        {
          'packageName': 'test.app',
          'appName': 'Test',
          'title': 'captured private',
          'text': 'body',
          'timestamp': 123,
          'id': 'captured-native',
        },
        id: 'captured-id',
        now: DateTime.utc(2026),
        encryptedRelay: (_) async => relayed++,
      );
      expect(relayed, 1);
      expect(await db.query('notification_event'), hasLength(1));
      facade.clearSessionView();
      expect(container.read(notificationFacadeProvider), isEmpty);
      tokens.value = b;
      container.invalidate(notificationFacadeProvider);
      facade = container.read(notificationFacadeProvider.notifier);
      await facade.load();
      expect(container.read(notificationFacadeProvider), isEmpty);
      expect(await facade.loadRecent(limit: 10), isEmpty);
      expect(await facade.loadOlder(limit: 10, offset: 0), isEmpty);
      await facade.removeMany(['owned-id']);
      tokens.value = a;
      container.invalidate(notificationFacadeProvider);
      facade = container.read(notificationFacadeProvider.notifier);
      await facade.load();
      expect(
        container.read(notificationFacadeProvider).single.title,
        'private',
      );
    },
  );

  test('handleNativeEvent is a no-op when the package is unwatched', () async {
    final sent = <MapEntry<String, Map<String, dynamic>>>[];
    final container = buildContainer(sent);
    final facade = container.read(notificationFacadeProvider.notifier);
    final watchedApps = container.read(watchedAppsProvider.notifier);

    // Both classes' constructors kick off a fire-and-forget initial
    // load; awaiting the same (idempotent) method explicitly here makes
    // the test deterministic instead of racing the container's disposal
    // in tearDown against whichever finishes last. In tests the
    // The test starts with a persisted empty selection, so every package
    // is unwatched without depending on the native installed-apps plugin.
    await facade.load();
    await watchedApps.load();

    await facade.handleNativeEvent(
      {
        'packageName': 'com.example.unwatched',
        'appName': 'Unwatched App',
        'title': 'Hi',
        'text': 'there',
        'id': 'native-1',
      },
      id: 'evt-1',
      now: DateTime.now(),
    );

    expect(facade.state, isEmpty);
    expect(sent, isEmpty);
  });

  test(
    'a native dismissal is ignored -- the stored event is kept (issue #59)',
    () async {
      final sent = <MapEntry<String, Map<String, dynamic>>>[];
      final container = buildContainer(sent);
      final facade = container.read(notificationFacadeProvider.notifier);
      // See the explicit-load comment in the test above -- same reasoning.
      await facade.load();

      // Seed directly via add() (bypasses the watched-package gate, which
      // is already covered by the test above) so this test only exercises
      // dismissal: native removal is now a no-op, the event must remain.
      await facade.add(
        NotificationEvent(
          id: 'evt-1',
          nativeId: 'native-1',
          packageName: 'com.example.chat',
          appName: 'Chat',
          title: 'New message',
          text: 'Hello',
          encrypted: '',
          timestamp: DateTime.now(),
          createdAt: DateTime.now(),
        ),
      );
      expect(facade.state, hasLength(1));

      await facade.handleNativeRemoval({
        'packageName': 'com.example.chat',
        'id': 'native-1',
      });

      // Event must still be present -- native removals no longer delete.
      expect(facade.state, hasLength(1));
      expect(
        sent.any((e) => e.key == 'notification_removed'),
        isFalse,
        reason: 'no notificationRemoved peer message should be queued',
      );
    },
  );

  test(
    'sendTestNotification sends regardless of watched-apps state and does not persist locally',
    () async {
      final sent = <MapEntry<String, Map<String, dynamic>>>[];
      final container = buildContainer(sent);
      final facade = container.read(notificationFacadeProvider.notifier);
      final watchedApps = container.read(watchedAppsProvider.notifier);
      await facade.load();
      await watchedApps.load();

      // No packages watched (default in tests) -- sendTestNotification
      // must not be gated by this, unlike handleNativeEvent.
      expect(watchedApps.isWatched('mirrorline.diagnostics.test'), isFalse);

      final delivered = await facade.sendTestNotification(
        appName: 'Test App',
        title: 'Test Title',
        text: 'Test body',
      );

      expect(delivered, isTrue);
      expect(
        facade.state,
        isEmpty,
        reason: 'sender does not get a local copy of its own test event',
      );
      final message = sent.singleWhere((e) => e.key == 'notification_mirrored');
      expect(message.value['packageName'], 'mirrorline.diagnostics.test');
      expect(message.value['appName'], 'Test App');
      expect(message.value['title'], 'Test Title');
      expect(message.value['text'], 'Test body');
    },
  );
}
