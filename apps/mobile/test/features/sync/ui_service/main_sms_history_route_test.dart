import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';
import 'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_dependencies.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_lifecycle_service.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';
import 'package:mirrorline/features/sync/ui/main_sms_history_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cursor implements SmsObservationPageCursor {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reader implements MainSmsObservationHistory {
  final pages = <Completer<SmsObservationPage>>[];
  final limits = <int>[];
  @override
  Future<SmsObservationPage> read({
    int limit = 50,
    SmsObservationPageCursor? before,
  }) {
    limits.add(limit);
    final page = Completer<SmsObservationPage>();
    pages.add(page);
    return page.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Service implements MainSmsObservationHistoryService {
  final captures = <Completer<MainSmsObservationHistory?>>[];
  @override
  Future<MainSmsObservationHistory?> captureCurrent() {
    final capture = Completer<MainSmsObservationHistory?>();
    captures.add(capture);
    return capture.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tokens implements AccountTokenStore {
  @override
  Future<AccountTokenSet?> read() async => null;
  @override
  Future<void> clear() async {}
  @override
  Future<void> write(AccountTokenSet tokens) async {}
}

class _Gateway implements AccountApiGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Account implements AccountSessionFacade {
  final changes = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get sessionChanges => changes.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Peer extends StateNotifier<Peer?> implements PeerFacade {
  _Peer()
    : super(
        Peer(
          id: 'id',
          deviceName: 'phone',
          role: 'main',
          ip: '',
          port: 0,
          key: '',
          publicKey: '',
          createdAt: DateTime.utc(2026),
        ),
      );
  void rename() => state = state!.copyWith(deviceName: 'renamed');
  @override
  Future<void> createPeer(String role) async =>
      state = state!.copyWith(role: role);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync() : super(false);
  @override
  Future<SyncRefreshOutcome> refresh() async => SyncRefreshOutcome.success;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SmsObservationView _sms(String source, String body, String label) =>
    SmsObservationView(
      senderDeviceId: source,
      id: body,
      address: 'same address',
      body: body,
      threadId: 'thread',
      contactName: '',
      observedAt: 1,
      sourceLabel: label,
    );

void main() {
  test(
    'SMS invalidation subscription is disposed and can be reopened',
    () async {
      final account = _Account();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(account),
          peerFacadeProvider.overrideWith((_) => _Peer()),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await account.changes.close();
      });
      var subscription = container.listen(
        mainSmsHistoryInvalidationsProvider,
        (_, _) {},
      );
      expect(account.changes.hasListener, isTrue);
      subscription.close();
      await container.pump();
      expect(account.changes.hasListener, isFalse);
      subscription = container.listen(
        mainSmsHistoryInvalidationsProvider,
        (_, _) {},
      );
      expect(account.changes.hasListener, isTrue);
      subscription.close();
      await container.pump();
      expect(account.changes.hasListener, isFalse);
    },
  );

  testWidgets(
    'authenticated Main SMS filter reaches scoped read-only history and fences session',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final service = _Service();
      final invalidations = StreamController<void>.broadcast(sync: true);
      addTearDown(invalidations.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            keyLifecycleControllerProvider.overrideWith((ref) async => null),
            mainSmsObservationHistoryServiceProvider.overrideWithValue(service),
            mainSmsHistoryInvalidationsProvider.overrideWithValue(
              invalidations.stream,
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: [Locale('en'), Locale('tr')],
            home: AuthenticatedAppShell(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Source SMS history'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'SMS'));
      await tester.pump();
      await tester.tap(find.text('Source SMS history'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(MainSmsHistoryRoute), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      final reader = _Reader();
      service.captures.single.complete(reader);
      await tester.pump();
      reader.pages.single.complete(
        SmsObservationPage([
          _sms('private-source-a', 'message one', 'Desk'),
          _sms('private-source-b', 'message two', 'Desk'),
          _sms('private-source-c', 'message three', ''),
        ], _Cursor()),
      );
      await tester.pumpAndSettle();
      expect(find.text('message one'), findsOneWidget);
      expect(find.text('message two'), findsOneWidget);
      expect(find.text('Desk · Source phone 1'), findsOneWidget);
      expect(find.text('Desk · Source phone 2'), findsOneWidget);
      expect(find.text('Source phone 3'), findsOneWidget);
      expect(find.text('private-source-a'), findsNothing);
      expect(find.text('Reply'), findsNothing);
      expect(find.text('Delete'), findsNothing);
      await tester.tap(find.text('Load more'));
      await tester.pump();
      expect(reader.limits, [50, 50]);
      invalidations.add(null);
      await tester.pump();
      expect(find.text('message one'), findsNothing);
      expect(find.text('message two'), findsNothing);
      expect(find.text('Session changed. Reopen history.'), findsOneWidget);
      reader.pages.last.complete(
        SmsObservationPage([
          _sms('private-source-a', 'late old', 'Phone A'),
        ], null),
      );
      await tester.pumpAndSettle();
      expect(find.text('late old'), findsNothing);
    },
  );

  testWidgets('account logout intent clears an open history route', (
    tester,
  ) async {
    final service = _Service();
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: _Tokens(),
    );
    addTearDown(account.dispose);
    final container = ProviderContainer(
      overrides: [
        accountSessionFacadeProvider.overrideWithValue(account),
        peerFacadeProvider.overrideWith((_) => _Peer()),
        mainSmsObservationHistoryServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MainSmsHistoryRoute()),
      ),
    );
    await tester.pump();
    final reader = _Reader();
    service.captures.single.complete(reader);
    await tester.pump();
    reader.pages.single.complete(
      SmsObservationPage([_sms('source', 'private body', 'Phone')], null),
    );
    await tester.pumpAndSettle();
    expect(find.text('private body'), findsOneWidget);
    await account.logout();
    await tester.pump();
    expect(find.text('private body'), findsNothing);
    expect(find.text('Session changed. Reopen history.'), findsOneWidget);
  });

  testWidgets('normal Source activation clears an open Main history route', (
    tester,
  ) async {
    final service = _Service();
    final account = _Account();
    addTearDown(account.changes.close);
    final container = ProviderContainer(
      overrides: [
        accountSessionFacadeProvider.overrideWithValue(account),
        peerFacadeProvider.overrideWith((_) => _Peer()),
        syncFacadeProvider.overrideWith((_) => _Sync()),
        mainSmsObservationHistoryServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MainSmsHistoryRoute()),
      ),
    );
    await tester.pump();
    final reader = _Reader();
    service.captures.single.complete(reader);
    await tester.pump();
    reader.pages.single.complete(
      SmsObservationPage([_sms('source', 'private body', 'Phone')], null),
    );
    await tester.pumpAndSettle();
    expect(find.text('private body'), findsOneWidget);
    (container.read(peerFacadeProvider.notifier) as _Peer).rename();
    await tester.pump();
    expect(find.text('private body'), findsOneWidget);
    expect(
      await container.read(sourceRoleActivationControllerProvider).activate(),
      SourceRoleActivationResult.activated,
    );
    await tester.pump();
    expect(find.text('private body'), findsNothing);
    expect(find.text('Session changed. Reopen history.'), findsOneWidget);
  });

  for (final locale in ['en', 'tr']) {
    testWidgets('history loading, failure retry and empty state: $locale', (
      tester,
    ) async {
      final service = _Service();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mainSmsObservationHistoryServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: const [Locale('en'), Locale('tr')],
            home: const MainSmsHistoryRoute(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      service.captures.single.complete(null);
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en'
              ? 'SMS history is unavailable.'
              : 'SMS geçmişi kullanılamıyor.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(locale == 'en' ? 'Retry' : 'Yeniden dene'));
      await tester.pump();
      final reader = _Reader();
      service.captures.last.complete(reader);
      await tester.pump();
      reader.pages.single.complete(const SmsObservationPage([], null));
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en' ? 'No Source SMS yet.' : 'Henüz kaynak SMS yok.',
        ),
        findsOneWidget,
      );
    });
  }
}
