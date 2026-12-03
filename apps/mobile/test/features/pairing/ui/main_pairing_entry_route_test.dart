import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';

class _Facade implements ServerPairingFacade {
  final pending = Completer<ServerPairingResult<PairingEligibility>>();
  @override
  List<ServerPairingTransaction> get recoveredTransactions => [];
  @override
  Future<ServerPairingResult<PairingEligibility>> eligibility() =>
      pending.future;
  @override
  Future<ServerPairingResult<List<PairingDeviceSummary>>> devices() async =>
      const ServerPairingSuccess([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final locale in ['en', 'tr']) {
    Future<void> open(
      WidgetTester tester,
      Future<PairingFlowPresenter?> Function() load,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mainPairingPresenterProvider.overrideWith((ref) => load()),
          ],
          child: MaterialApp(
            locale: Locale(locale),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const MainPairingRoute(),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets(
      'preparation announces status and back ignores late completion ($locale)',
      (tester) async {
        final pending = Completer<PairingFlowPresenter?>();
        final facade = _Facade();
        final presenter = PairingFlowPresenter(
          controller: ServerPairingController(facade),
          isMain: true,
        );
        addTearDown(presenter.dispose);
        await open(tester, () => pending.future);
        final status = locale == 'tr'
            ? 'Eşleştirme hazırlanıyor…'
            : 'Preparing pairing…';
        expect(find.text(status), findsOneWidget);
        expect(
          tester.getSemantics(find.text(status)).flagsCollection.isLiveRegion,
          isTrue,
        );
        expect(find.byType(ExcludeSemantics), findsWidgets);
        await tester.tap(find.text(locale == 'tr' ? 'Geri' : 'Back'));
        await tester.pumpAndSettle();
        pending.complete(presenter);
        await tester.pump();
        expect(find.text('Open'), findsOneWidget);
        expect(find.byType(MainPairingRoute), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('system back exits preparation ($locale)', (tester) async {
      final pending = Completer<PairingFlowPresenter?>();
      await open(tester, () => pending.future);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      pending.complete(null);
      await tester.pump();
      expect(find.text('Open'), findsOneWidget);
      expect(find.byType(MainPairingRoute), findsNothing);
    });

    testWidgets('completion enters eligibility ($locale)', (tester) async {
      final pending = Completer<PairingFlowPresenter?>();
      final facade = _Facade();
      final presenter = PairingFlowPresenter(
        controller: ServerPairingController(facade),
        isMain: true,
      );
      addTearDown(presenter.dispose);
      await open(tester, () => pending.future);
      pending.complete(presenter);
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          locale == 'tr'
              ? 'Eşleştirme uygunluğu kontrol ediliyor…'
              : 'Checking pairing availability…',
        ),
        findsOneWidget,
      );
      facade.pending.complete(
        const ServerPairingSuccess(
          PairingEligibility(
            capacity: PairingCapacity(current: 0, maximum: 5),
            eligible: true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          locale == 'tr' ? '0 / 5 Kaynak Telefon' : '0 / 5 Source Phones',
        ),
        findsOneWidget,
      );
    });

    for (final fails in [true, false]) {
      testWidgets(
        '${fails ? 'error' : 'null'} retries once while pending ($locale)',
        (tester) async {
          final retry = Completer<PairingFlowPresenter?>();
          var calls = 0;
          await open(tester, () {
            calls++;
            if (calls == 1) {
              return fails
                  ? Future.error(StateError('unavailable'))
                  : Future.value(null);
            }
            return retry.future;
          });
          await tester.pump();
          expect(
            find.text(
              locale == 'tr'
                  ? 'Eşleştirme kullanılamıyor'
                  : 'Pairing unavailable',
            ),
            findsOneWidget,
          );
          await tester.tap(
            find.text(locale == 'tr' ? 'Yeniden dene' : 'Retry'),
          );
          await tester.pump();
          expect(calls, 2);
          expect(
            find.text(
              locale == 'tr'
                  ? 'Eşleştirme hazırlanıyor…'
                  : 'Preparing pairing…',
            ),
            findsOneWidget,
          );
          expect(find.text(locale == 'tr' ? 'Geri' : 'Back'), findsOneWidget);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(
            find.text(locale == 'tr' ? 'Yeniden dene' : 'Retry'),
            findsNothing,
          );
          await tester.pump();
          expect(calls, 2);
          retry.complete(null);
          await tester.pump();
          expect(
            find.text(
              locale == 'tr'
                  ? 'Eşleştirme kullanılamıyor'
                  : 'Pairing unavailable',
            ),
            findsOneWidget,
          );
        },
      );
    }
  }
}
