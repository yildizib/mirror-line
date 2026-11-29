import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_device_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';

class _Account implements AccountController {
  final transitions = StreamController<int>.broadcast(sync: true);
  final requests = <Completer<List<RegisteredDeviceView>?>>[];
  @override
  int accountGeneration = 0;
  @override
  Stream<int> get accountTransitions => transitions.stream;
  @override
  Future<List<RegisteredDeviceView>?> registeredDevices() {
    final request = Completer<List<RegisteredDeviceView>?>();
    requests.add(request);
    return request.future;
  }

  void transition() => transitions.add(++accountGeneration);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _phone = RegisteredDeviceView(
  displayName: 'Family phone',
  role: RegisteredDeviceRole.source,
  status: RegisteredDeviceStatus.active,
  createdAt: DateTime.utc(2026),
  isCurrentDevice: false,
);

void main() {
  void expectInvalidated() {
    expect(
      find.text('Account session changed. Open registered devices again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Family phone'), findsNothing);
  }

  Future<void> show(WidgetTester tester, _Account account) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [accountControllerProvider.overrideWithValue(account)],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          home: const AccountDevicesRoute(),
        ),
      ),
    );
  }

  testWidgets('loading, failure, retry and empty are rendered', (tester) async {
    final account = _Account();
    addTearDown(account.transitions.close);
    await show(tester, account);
    expect(
      tester
          .widget<RegisteredDevicesScreen>(find.byType(RegisteredDevicesScreen))
          .loading,
      isTrue,
    );
    account.requests.single.complete(null);
    await tester.pump();
    expect(find.text('Couldn’t load devices.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(account.requests, hasLength(2));
    account.requests.last.complete([]);
    await tester.pump();
    expect(find.text('No registered devices.'), findsOneWidget);
  });

  testWidgets('detail and back remain read-only, transition clears detail', (
    tester,
  ) async {
    final account = _Account();
    addTearDown(account.transitions.close);
    await show(tester, account);
    account.requests.single.complete([_phone]);
    await tester.pump();
    expect(find.text('Family phone'), findsOneWidget);
    expect(find.text('Remove connection'), findsNothing);
    await tester.tap(find.text('View details'));
    await tester.pump();
    expect(find.byType(RegisteredDeviceDetailScreen), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pump();
    expect(find.byType(RegisteredDevicesScreen), findsOneWidget);
    await tester.tap(find.text('View details'));
    await tester.pump();
    account.transition();
    await tester.pump();
    expectInvalidated();
    expect(find.byType(RegisteredDeviceDetailScreen), findsNothing);
    expect(account.requests, hasLength(1));
  });

  testWidgets('late account A response and retry cannot load account B', (
    tester,
  ) async {
    final account = _Account();
    addTearDown(account.transitions.close);
    await show(tester, account);
    account.transition();
    account.requests.single.complete([_phone]);
    await tester.pump();
    expectInvalidated();
    expect(account.requests, hasLength(1));
  });

  testWidgets(
    'transition clears populated list and disposal fences completion',
    (tester) async {
      final account = _Account();
      addTearDown(account.transitions.close);
      await show(tester, account);
      account.requests.single.complete([_phone]);
      await tester.pump();
      expect(find.text('Family phone'), findsOneWidget);
      account.transition();
      await tester.pump();
      expectInvalidated();

      final second = _Account();
      addTearDown(second.transitions.close);
      await tester.pumpWidget(const SizedBox());
      await show(tester, second);
      await tester.pumpWidget(const SizedBox());
      second.requests.single.complete([_phone]);
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'controller replacement invalidates without loading new account',
    (tester) async {
      final first = _Account();
      final second = _Account();
      addTearDown(first.transitions.close);
      addTearDown(second.transitions.close);
      final selected = StateProvider<_Account>((_) => first);
      final container = ProviderContainer(
        overrides: [
          accountControllerProvider.overrideWith((ref) => ref.watch(selected)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            home: const AccountDevicesRoute(),
          ),
        ),
      );
      first.requests.single.complete([_phone]);
      await tester.pump();
      await tester.tap(find.text('View details'));
      await tester.pump();
      container.read(selected.notifier).state = second;
      await tester.pump();
      expectInvalidated();
      expect(second.requests, isEmpty);
    },
  );

  testWidgets('synchronous transition during rebuild is safe', (tester) async {
    final account = _Account();
    addTearDown(account.transitions.close);
    final trigger = ValueNotifier(false);
    addTearDown(trigger.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [accountControllerProvider.overrideWithValue(account)],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          home: Stack(
            children: [
              const AccountDevicesRoute(),
              ValueListenableBuilder<bool>(
                valueListenable: trigger,
                builder: (_, value, _) {
                  if (value) account.transition();
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ),
      ),
    );
    account.requests.single.complete([_phone]);
    await tester.pump();
    trigger.value = true;
    await tester.pump();
    await tester.pump();
    expectInvalidated();
    expect(tester.takeException(), isNull);
  });

  testWidgets('security hub opens registered devices', (tester) async {
    final account = _Account();
    addTearDown(account.transitions.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [accountControllerProvider.overrideWithValue(account)],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          home: const SecurityHubScreen(),
        ),
      ),
    );
    await tester.tap(find.text('Registered devices'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AccountDevicesRoute), findsOneWidget);
    account.requests.single.complete([]);
    await tester.pump();
    expect(find.text('No registered devices.'), findsOneWidget);
  });
}
