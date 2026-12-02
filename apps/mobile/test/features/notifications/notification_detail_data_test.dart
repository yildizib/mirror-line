import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_detail_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _a = AccountTokenSet(
  accessToken: 'a',
  refreshToken: 'ra',
  userId: 'user-a',
  deviceId: 'device',
);
const _b = AccountTokenSet(
  accessToken: 'b',
  refreshToken: 'rb',
  userId: 'user-b',
  deviceId: 'device',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = _a;
  int reads = 0;
  int? blockAt;
  Completer<void>? started;
  Completer<void>? release;
  bool fail = false;
  @override
  Future<AccountTokenSet?> read() async {
    reads++;
    if (fail) throw StateError('storage unavailable');
    if (reads == blockAt) {
      started!.complete();
      await release!.future;
    }
    return value;
  }

  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class _Account implements AccountSessionFacade {
  _Account(this.tokenStore);
  @override
  final AccountTokenStore tokenStore;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  late Directory dir;
  late PathProviderPlatform oldPaths;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    oldPaths = PathProviderPlatform.instance;
    dir = await Directory.systemTemp.createTemp('mirrorline_detail_data');
    PathProviderPlatform.instance = _Paths(dir.path);
  });
  tearDown(() async {
    await AppDatabase.instance.close();
    PathProviderPlatform.instance = oldPaths;
    await dir.delete(recursive: true);
  });

  NotificationEvent event(String id, int offset) => NotificationEvent(
    id: id,
    nativeId: 'native-$id',
    packageName: 'example.app',
    appName: 'Example',
    title: 'Private $id',
    text: 'Body',
    encrypted: '',
    timestamp: DateTime.utc(2026).add(Duration(minutes: offset)),
    createdAt: DateTime.utc(2026),
  );

  Future<void> insertOwned(
    String id,
    int offset,
    AccountTokenSet? owner,
  ) async {
    final dao = NotificationEventDao();
    final values = await dao.encryptForStorage(event(id, offset));
    await (await AppDatabase.instance.database).insert('notification_event', {
      ...values,
      'owner_user_id': owner?.userId,
      'owner_device_id': owner?.deviceId,
    });
  }

  ProviderContainer create(_Tokens tokens) {
    final container = ProviderContainer(
      overrides: [
        accountSessionFacadeProvider.overrideWithValue(_Account(tokens)),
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
    return container;
  }

  test(
    'exact id lookup reaches older rows and respects account and legacy scope',
    () async {
      for (var i = 0; i < 60; i++) {
        await insertOwned('event-$i', i, _a);
      }
      await insertOwned('legacy', 0, null);
      final tokens = _Tokens();
      final container = create(tokens);
      final facade = container.read(notificationFacadeProvider.notifier);
      await facade.load();
      expect(
        (await facade.loadRecent(limit: 50)).map((e) => e.id),
        isNot(contains('event-0')),
      );
      expect((await facade.loadById('event-0'))!.title, 'Private event-0');
      expect(await facade.loadById('missing'), isNull);
      tokens.value = _b;
      expect(await facade.loadById('event-0'), isNull);
      expect((await facade.loadById('legacy'))!.id, 'legacy');
      tokens.value = _a;
      expect((await facade.loadById('event-0'))!.id, 'event-0');
    },
  );

  test('suspended or switched session fences in-flight read', () async {
    await insertOwned('owned', 1, _a);
    final tokens = _Tokens();
    final container = create(tokens);
    final facade = container.read(notificationFacadeProvider.notifier);
    await facade.load();
    tokens.blockAt = tokens.reads + 2;
    tokens.started = Completer<void>();
    tokens.release = Completer<void>();
    final pending = facade.loadById('owned');
    await tokens.started!.future;
    facade.clearSessionView();
    tokens.value = _b;
    tokens.release!.complete();
    await expectLater(pending, throwsStateError);
    await expectLater(facade.loadById('owned'), throwsStateError);
  });

  test('token switch alone rejects an in-flight old-account read', () async {
    await insertOwned('owned', 1, _a);
    final tokens = _Tokens();
    final container = create(tokens);
    final facade = container.read(notificationFacadeProvider.notifier);
    await facade.load();
    tokens.blockAt = tokens.reads + 2;
    tokens.started = Completer<void>();
    tokens.release = Completer<void>();
    final pending = facade.loadById('owned');
    await tokens.started!.future;
    tokens.value = _b;
    tokens.release!.complete();
    await expectLater(pending, throwsStateError);
    expect(await facade.loadById('owned'), isNull);
  });

  test(
    'deletion invalidates detail and corrupted ciphertext reports failure',
    () async {
      await insertOwned('owned', 1, _a);
      final tokens = _Tokens();
      final container = create(tokens);
      final facade = container.read(notificationFacadeProvider.notifier);
      await facade.load();
      final sub = container.listen(
        notificationDetailProvider('owned'),
        (_, _) {},
      );
      addTearDown(sub.close);
      expect(
        (await container.read(notificationDetailProvider('owned').future))!.id,
        'owned',
      );
      await facade.removeMany(['owned']);
      expect(
        await container.read(notificationDetailProvider('owned').future),
        isNull,
      );
      final db = await AppDatabase.instance.database;
      await db.insert('notification_event', {
        'id': 'broken',
        'native_id': '',
        'package_name': '',
        'app_name': '',
        'title': 'v1:invalid',
        'text': '',
        'encrypted': '',
        'timestamp': 1,
        'created_at': 1,
        'owner_user_id': _a.userId,
        'owner_device_id': _a.deviceId,
      });
      final broken = container.listen(
        notificationDetailProvider('broken'),
        (_, _) {},
      );
      addTearDown(broken.close);
      await expectLater(
        container.read(notificationDetailProvider('broken').future),
        throwsStateError,
      );
    },
  );

  test(
    'provider distinguishes missing and token read failure and allows retry',
    () async {
      final tokens = _Tokens();
      final container = create(tokens);
      final facade = container.read(notificationFacadeProvider.notifier);
      await facade.load();
      final subscription = container.listen(
        notificationDetailProvider('missing'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      expect(
        await container.read(notificationDetailProvider('missing').future),
        isNull,
      );
      tokens.fail = true;
      container.invalidate(notificationDetailProvider('missing'));
      await expectLater(
        container.read(notificationDetailProvider('missing').future),
        throwsStateError,
      );
      tokens.fail = false;
      container.invalidate(notificationDetailProvider('missing'));
      expect(
        await container.read(notificationDetailProvider('missing').future),
        isNull,
      );
    },
  );
}
