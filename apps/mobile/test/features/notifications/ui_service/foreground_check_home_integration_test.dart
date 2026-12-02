import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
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
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/notifications/ui_service/foreground_notification_check_controller.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _a = AccountTokenSet(
  accessToken: 'a',
  refreshToken: 'ra',
  userId: '11111111-1111-4111-8111-111111111111',
  deviceId: '22222222-2222-4222-8222-222222222222',
);
const _b = AccountTokenSet(
  accessToken: 'b',
  refreshToken: 'rb',
  userId: '33333333-3333-4333-8333-333333333333',
  deviceId: '22222222-2222-4222-8222-222222222222',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = _a;
  @override
  Future<AccountTokenSet?> read() async => value;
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

class _Coordinator implements NotificationRelayCoordinator {
  _Coordinator({this.failAfterCommit = false, this.holdAfterCommit});
  final bool failAfterCommit;
  final Completer<void>? holdAfterCommit;
  final committed = Completer<void>();
  @override
  Future<NotificationPullResult> receive({
    required Future<bool> Function() foregroundCurrent,
  }) async {
    final now = DateTime.now();
    final values = await NotificationEventDao().encryptForStorage(
      NotificationEvent(
        id: 'relay:fixture',
        nativeId: 'private-native',
        packageName: 'example.app',
        appName: 'Example',
        title: 'Private title',
        text: 'Private body',
        encrypted: '',
        timestamp: now,
        createdAt: now,
      ),
    );
    await (await AppDatabase.instance.database).insert('notification_event', {
      ...values,
      'owner_user_id': _a.userId,
      'owner_device_id': _a.deviceId,
    });
    committed.complete();
    await holdAfterCommit?.future;
    if (failAfterCommit) throw StateError('later page failed');
    return const NotificationPullResult(received: 1, hasMore: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  late Directory dir;
  late PathProviderPlatform originalPaths;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    originalPaths = PathProviderPlatform.instance;
    dir = await Directory.systemTemp.createTemp('mirrorline_check_home');
    PathProviderPlatform.instance = _Paths(dir.path);
  });
  tearDown(() async {
    await AppDatabase.instance.close();
    PathProviderPlatform.instance = originalPaths;
    await dir.delete(recursive: true);
  });

  ProviderContainer create(_Tokens tokens, _Coordinator coordinator) {
    final container = ProviderContainer(
      overrides: [
        accountSessionFacadeProvider.overrideWithValue(_Account(tokens)),
        notificationRelayCoordinatorProvider.overrideWith(
          (ref) async => coordinator,
        ),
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
        callFacadeProvider.overrideWith(
          (ref) => CallFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => false,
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
        smsFacadeProvider.overrideWith(
          (ref) => SmsFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => false,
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

  Future<void> waitFor(
    ProviderContainer container,
    bool Function(List<HomeFeedItem>) predicate,
  ) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (predicate(container.read(homeFeedPaginatedProvider).items)) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('Home feed did not reach expected state');
  }

  for (final fails in [false, true]) {
    test(
      'check refreshes locally committed feed when later failure=$fails',
      () async {
        final tokens = _Tokens();
        final container = create(tokens, _Coordinator(failAfterCommit: fails));
        final feedSub = container.listen(homeFeedPaginatedProvider, (_, _) {});
        final checkSub = container.listen(
          foregroundNotificationCheckControllerProvider,
          (_, _) {},
        );
        addTearDown(feedSub.close);
        addTearDown(checkSub.close);
        await container.read(homeFeedPaginatedProvider.notifier).loadInitial();
        final controller = container.read(
          foregroundNotificationCheckControllerProvider,
        );
        await controller.check();
        await waitFor(
          container,
          (items) => items.any((item) => item.id == 'relay:fixture'),
        );
        final event = container
            .read(homeFeedPaginatedProvider)
            .items
            .whereType<NotificationFeedItem>()
            .single
            .event;
        expect(event.title, 'Private title');
        expect(controller.failed, fails);
        expect(controller.received, fails ? null : 1);
      },
    );
  }

  test('account switch after commit cannot expose old owned row', () async {
    final tokens = _Tokens();
    final gate = Completer<void>();
    final coordinator = _Coordinator(
      failAfterCommit: true,
      holdAfterCommit: gate,
    );
    final container = create(tokens, coordinator);
    final feedSub = container.listen(homeFeedPaginatedProvider, (_, _) {});
    final checkSub = container.listen(
      foregroundNotificationCheckControllerProvider,
      (_, _) {},
    );
    addTearDown(feedSub.close);
    addTearDown(checkSub.close);
    await container.read(homeFeedPaginatedProvider.notifier).loadInitial();
    final check = container
        .read(foregroundNotificationCheckControllerProvider)
        .check();
    await coordinator.committed.future;
    container.read(notificationFacadeProvider.notifier).clearSessionView();
    tokens.value = _b;
    container.invalidate(notificationFacadeProvider);
    container.invalidate(homeFeedPaginatedProvider);
    gate.complete();
    await check;
    await container.read(homeFeedPaginatedProvider.notifier).loadInitial();
    expect(
      container
          .read(homeFeedPaginatedProvider)
          .items
          .whereType<NotificationFeedItem>(),
      isEmpty,
    );
    tokens.value = _a;
    container.invalidate(notificationFacadeProvider);
    container.invalidate(homeFeedPaginatedProvider);
    await container.read(homeFeedPaginatedProvider.notifier).loadInitial();
    await waitFor(
      container,
      (items) => items.any((item) => item.id == 'relay:fixture'),
    );
  });
}
