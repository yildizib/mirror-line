import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/facade/relay_test_facade.dart';
import 'package:mirrorline/features/sync/ui/relay_test_route.dart';
import 'package:mirrorline/features/sync/ui_service/relay_test_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Facade implements RelayTestFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller extends RelayTestController {
  _Controller(this.label) : super(_Facade());
  final String label;
  bool disposed = false;
  bool _consent = false;
  int withdrawals = 0;

  @override
  bool get consent => _consent;

  @override
  void setConsent(bool value) {
    if (!value && _consent) withdrawals++;
    _consent = value;
    notifyListeners();
  }

  @override
  List<RelayTestPeer> get peers => [RelayTestPeer('private-id', label)];

  @override
  String? get selectedPeerId => 'private-id';

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

void main() {
  testWidgets('leaving disposes route data; reopening does not show old peer', (
    tester,
  ) async {
    final created = <_Controller>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          relayTestControllerProvider.overrideWith((ref) async {
            final controller = _Controller(
              created.isEmpty ? 'Old phone' : 'New phone',
            );
            created.add(controller);
            ref.onDispose(controller.dispose);
            return controller;
          }),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RelayTestRoute(),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Old phone'), findsOneWidget);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(created.first.consent, isTrue);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    expect(created.first.withdrawals, 1);
    await tester.pumpAndSettle();
    expect(created.first.disposed, isTrue);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Old phone'), findsNothing);
    expect(find.text('New phone'), findsOneWidget);
    expect(find.text('private-id'), findsNothing);
  });

  testWidgets('background withdraws consent and resume never restores it', (
    tester,
  ) async {
    final controller = _Controller('Family phone');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          relayTestControllerProvider.overrideWith((ref) async {
            ref.onDispose(controller.dispose);
            return controller;
          }),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: RelayTestRoute(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(controller.consent, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(controller.consent, isFalse);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(controller.consent, isFalse);
    expect(controller.withdrawals, 1);
  });
}
