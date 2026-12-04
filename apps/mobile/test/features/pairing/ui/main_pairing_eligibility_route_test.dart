import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';

class _Facade implements ServerPairingFacade {
  @override
  List<ServerPairingTransaction> get recoveredTransactions => [];
  Completer<ServerPairingResult<PairingEligibility>>? pending;
  int current = 0;
  int creates = 0;
  int checks = 0;
  bool eligible = true;
  @override
  Future<ServerPairingResult<PairingEligibility>> eligibility() async {
    checks++;
    if (pending != null) return pending!.future;
    return ServerPairingSuccess(
      PairingEligibility(
        capacity: PairingCapacity(current: current, maximum: 5),
        eligible: eligible && current < 5,
      ),
    );
  }

  @override
  Future<ServerPairingResult<List<PairingDeviceSummary>>> devices() async =>
      ServerPairingSuccess([
        for (var i = 0; i < current; i++)
          PairingDeviceSummary(
            deviceId: '$i',
            role: ServerPairingRole.source,
            status: ServerPairingDeviceStatus.active,
            displayName: 'Source $i',
            createdAt: DateTime.utc(2026),
          ),
      ]);
  @override
  Future<ServerPairingResult<ServerPairingTransaction>> createMain() async {
    creates++;
    return const ServerPairingFailureResult(
      ServerPairingFailure(ServerPairingFailureCode.unavailable),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final locale in ['en', 'tr']) {
    testWidgets('Main checks, retries, and opens introduction ($locale)', (
      tester,
    ) async {
      final facade = _Facade()..pending = Completer();
      final presenter = PairingFlowPresenter(
        controller: ServerPairingController(facade),
        isMain: true,
      );
      addTearDown(presenter.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: Locale(locale),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: ApprovedPairingFlow(
              presenter: presenter,
              onExit: () {},
              onCompleted: () {},
              onManageDevices: () {},
            ),
          ),
        ),
      );
      expect(presenter.destination, PairingDestination.eligibility);
      final checking = locale == 'tr'
          ? 'Eşleştirme uygunluğu kontrol ediliyor…'
          : 'Checking pairing availability…';
      expect(find.text(checking), findsOneWidget);
      expect(
        tester.getSemantics(find.text(checking)).flagsCollection.isLiveRegion,
        isTrue,
      );
      expect(find.bySemanticsLabel(checking), findsOneWidget);
      expect(facade.checks, 1);
      await presenter.create();
      expect(facade.creates, 0);
      facade.pending!.complete(
        const ServerPairingFailureResult(
          ServerPairingFailure(ServerPairingFailureCode.unavailable),
        ),
      );
      await tester.pump();
      expect(
        find.text(
          locale == 'tr'
              ? 'Eşleştirme şu anda başlatılamıyor.'
              : 'Pairing can’t be started right now.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(locale == 'tr' ? 'Tekrar dene' : 'Try again'),
        findsOneWidget,
      );
      facade.pending = Completer();
      await tester.tap(find.text(locale == 'tr' ? 'Tekrar dene' : 'Try again'));
      await tester.pump();
      expect(find.text(checking), findsOneWidget);
      await presenter.loadEligibility();
      expect(facade.checks, 2);
      facade.pending!.complete(
        const ServerPairingSuccess(
          PairingEligibility(
            capacity: PairingCapacity(current: 0, maximum: 5),
            eligible: true,
          ),
        ),
      );
      facade.pending = null;
      await tester.pump();
      expect(
        find.text(
          locale == 'tr' ? '0 / 5 Kaynak Telefon' : '0 / 5 Source Phones',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.text(locale == 'tr' ? 'Kaynak Telefon ekle' : 'Add Source Phone'),
      );
      await tester.pump();
      expect(
        find.text(
          locale == 'tr'
              ? 'Kaynak Telefonunu hazırla'
              : 'Get your Source Phone ready',
        ),
        findsOneWidget,
      );
      expect(facade.creates, 0);
    });
    for (final count in [1, 4, 5]) {
      testWidgets('Main source list uses received count $count ($locale)', (
        tester,
      ) async {
        final facade = _Facade()..current = count;
        final presenter = PairingFlowPresenter(
          controller: ServerPairingController(facade),
          isMain: true,
        );
        addTearDown(presenter.dispose);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              locale: Locale(locale),
              supportedLocales: const [Locale('en'), Locale('tr')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: ApprovedPairingFlow(
                presenter: presenter,
                onExit: () {},
                onCompleted: () {},
                onManageDevices: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.text(
            locale == 'tr'
                ? '$count / 5 Kaynak Telefon'
                : '$count / 5 Source Phones',
          ),
          findsOneWidget,
        );
        expect(find.text('Source 0'), findsOneWidget);
        final button = tester.widget<FilledButton>(
          find.widgetWithText(
            FilledButton,
            locale == 'tr' ? 'Kaynak Telefon ekle' : 'Add Source Phone',
          ),
        );
        expect(button.onPressed == null, count == 5);
        if (count == 5) {
          expect(
            find.text(
              locale == 'tr'
                  ? 'Yeni bir Kaynak eklemek için önce mevcut Kaynaklardan birinin bağlantısını kaldır.'
                  : 'Remove an existing Source before adding a new one.',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              locale == 'tr'
                  ? 'Eşleştirme şu anda başlatılamıyor.'
                  : 'Pairing can’t be started right now.',
            ),
            findsNothing,
          );
          await presenter.create();
          expect(facade.creates, 0);
        }
      });
    }
  }

  testWidgets('disposed eligibility route ignores late completion', (
    tester,
  ) async {
    final facade = _Facade()..pending = Completer();
    final presenter = PairingFlowPresenter(
      controller: ServerPairingController(facade),
      isMain: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () {},
            onCompleted: () {},
            onManageDevices: () {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    presenter.dispose();
    facade.pending!.complete(
      const ServerPairingSuccess(
        PairingEligibility(
          capacity: PairingCapacity(current: 0, maximum: 5),
          eligible: true,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
