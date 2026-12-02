import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/home/ui/home_feed_screen.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const a = '11111111-1111-4111-8111-111111111111';
const b = '22222222-2222-4222-8222-222222222222';
const device = '33333333-3333-4333-8333-333333333333';
AccountTokenSet session(String user) => AccountTokenSet(
  userId: user,
  deviceId: device,
  accessToken: 'a$user',
  refreshToken: 'r$user',
);

class Tokens implements AccountTokenStore {
  AccountTokenSet? value = session(a);
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> clear() async => value = null;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
}

class Account implements AccountSessionFacade {
  Account(this.tokenStore);
  @override
  final AccountTokenStore tokenStore;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  Paths(this.path);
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
  for (final language in ['en', 'tr']) {
    testWidgets('$language exact notification detail is scoped to its owner', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('mirrorline_inbox_route'),
      );
      if (dir == null) throw StateError('No test directory');
      final originalPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = Paths(dir.path);
      addTearDown(() async {
        await AppDatabase.instance.close();
        PathProviderPlatform.instance = originalPaths;
        await dir.delete(recursive: true);
      });
      final now = DateTime.now();
      final dao = NotificationEventDao();
      final values = await tester.runAsync(
        () => dao.encryptForStorage(
          NotificationEvent(
            id: 'relay:fixture',
            nativeId: 'native',
            packageName: 'org.example.app',
            appName: 'Example app',
            title: 'Private title',
            text: 'Private text',
            encrypted: '',
            timestamp: now,
            createdAt: now,
          ),
        ),
      );
      if (values == null) throw StateError('No encrypted values');
      final second = await tester.runAsync(
        () => dao.encryptForStorage(
          NotificationEvent(
            id: 'relay:second',
            nativeId: 'native2',
            packageName: 'org.example.app',
            appName: 'Example app',
            title: 'Other title',
            text: 'Other text',
            encrypted: '',
            timestamp: now.subtract(const Duration(minutes: 1)),
            createdAt: now,
          ),
        ),
      );
      if (second == null) throw StateError('No encrypted values');
      second['owner_user_id'] = a;
      second['owner_device_id'] = device;
      await tester.runAsync(
        () async => (await AppDatabase.instance.database).insert(
          'notification_event',
          second,
        ),
      );
      values['owner_user_id'] = a;
      values['owner_device_id'] = device;
      await tester.runAsync(
        () async => (await AppDatabase.instance.database).insert(
          'notification_event',
          values,
        ),
      );
      final tokens = Tokens();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(Account(tokens)),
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
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: HomeFeedScreen()),
          ),
        ),
      );
      await tester.runAsync(() async {
        await container.read(notificationFacadeProvider.notifier).load();
        await container.read(homeFeedPaginatedProvider.notifier).loadInitial();
      });
      await tester.pump();
      await waitForFeed(tester, container);
      expect(find.text('Example app'), findsNWidgets(2));
      expect(find.text('Private title: Private text'), findsOneWidget);
      await tester.tap(find.text('Private title: Private text'));
      await tester.pump();
      await waitForText(tester, 'Private title');
      expect(find.text('Private text'), findsOneWidget);
      expect(
        find.text(language == 'en' ? 'View only' : 'Yalnızca görüntüleme'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('org.example.app'), findsNothing);
      expect(find.text('Other title'), findsNothing);
      expect(find.text('Other text'), findsNothing);
      expect(find.textContaining('relay:fixture'), findsNothing);
      tokens.value = session(b);
      container.read(notificationFacadeProvider.notifier).clearSessionView();
      container.invalidate(notificationFacadeProvider);
      container.invalidate(homeFeedPaginatedProvider);
      await tester.pump();
      await waitForFeed(tester, container);
      expect(find.text('Private title'), findsNothing);
      expect(find.text('Private text'), findsNothing);
      tokens.value = session(a);
      container.invalidate(notificationFacadeProvider);
      container.invalidate(homeFeedPaginatedProvider);
      await tester.runAsync(() async {
        await container.read(notificationFacadeProvider.notifier).load();
        await container.read(homeFeedPaginatedProvider.notifier).loadInitial();
      });
      await tester.pump();
      await waitForFeed(tester, container);
      expect(find.text('Private title'), findsOneWidget);
      expect(find.text('Private text'), findsOneWidget);
      await tester.runAsync(
        () => container.read(notificationFacadeProvider.notifier).removeMany([
          'relay:fixture',
        ]),
      );
      await tester.pump();
      await waitForText(
        tester,
        language == 'en'
            ? 'This notification is no longer available.'
            : 'Bu bildirim artık kullanılamıyor.',
      );
      expect(find.text('Private title'), findsNothing);
      expect(find.text('Private text'), findsNothing);
    });
  }
}

Future<void> waitForFeed(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    final state = container.read(homeFeedPaginatedProvider);
    if (state.hasLoadedInitial && !state.isLoading) return;
  }
  fail('Feed did not finish loading');
}

Future<void> waitForText(WidgetTester tester, String text) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (find.text(text).evaluate().isNotEmpty) return;
  }
  fail('Detail did not load');
}
