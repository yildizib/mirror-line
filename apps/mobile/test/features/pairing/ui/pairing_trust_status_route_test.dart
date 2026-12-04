import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';

const _privateId = '12345678-1234-4234-8234-123456789abc';
const _privateCode = 'ABCDEFGHJK';
final _future = DateTime.utc(2030);

ServerPairingTransaction transaction(
  ServerPairingRole role,
  ServerPairingState state,
) => ServerPairingTransaction(
  pairingId: _privateId,
  state: state,
  localRole: role,
  expiresAt: _future,
  capacity: const PairingCapacity(current: 0, maximum: 5),
  comparison:
      state == ServerPairingState.proofsVerified ||
          state == ServerPairingState.comparisonConfirmed
      ? const PairingComparisonValue('123456')
      : null,
);

class _Facade implements ServerPairingFacade {
  _Facade(this.role);
  final ServerPairingRole role;
  @override
  List<ServerPairingTransaction> recoveredTransactions = [];
  final confirmations = <bool>[];
  Completer<ServerPairingResult<ServerPairingTransaction>>? pending;
  ServerPairingResult<ServerPairingTransaction>? nextRefresh;
  int recoveries = 0;
  Completer<ServerPairingResult<List<ServerPairingTransaction>>>?
  pendingRecovery;

  @override
  Future<ServerPairingResult<List<ServerPairingTransaction>>>
  recoverPendingTransactions({String? pairingId}) async {
    recoveries++;
    if (pendingRecovery != null) return pendingRecovery!.future;
    return ServerPairingSuccess([
      transaction(role, ServerPairingState.comparisonConfirmed),
    ]);
  }

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> confirm(
    ServerPairingTransaction value,
    bool matches,
  ) {
    confirmations.add(matches);
    return pending?.future ??
        Future.value(
          ServerPairingSuccess(
            transaction(
              role,
              matches
                  ? ServerPairingState.comparisonConfirmed
                  : ServerPairingState.rejected,
            ),
          ),
        );
  }

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> refresh(
    ServerPairingTransaction value,
  ) async => nextRefresh ?? ServerPairingSuccess(value);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> showFlow(
    WidgetTester tester,
    PairingFlowPresenter presenter,
    String locale, {
    VoidCallback? onCompleted,
    VoidCallback? onManage,
    String? sourceName,
  }) async {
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
            onCompleted: onCompleted ?? () {},
            onManageDevices: onManage ?? () {},
            sourceName: sourceName,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  PairingFlowPresenter seeded(_Facade facade, ServerPairingState state) {
    final controller = ServerPairingController(facade)
      ..state = ServerPairingUiState(
        transaction: transaction(facade.role, state),
        capacity: const PairingCapacity(current: 0, maximum: 5),
      );
    return PairingFlowPresenter(
      controller: controller,
      isMain: facade.role == ServerPairingRole.main,
      clock: () => DateTime.utc(2026),
    );
  }

  for (final locale in ['en', 'tr']) {
    for (final role in ServerPairingRole.values) {
      for (final recoveryFails in [false, true]) {
        testWidgets(
          '$role uncertain confirmation recovery pending failure=$recoveryFails ($locale)',
          (tester) async {
            final facade = _Facade(role)..pending = Completer();
            final presenter = seeded(facade, ServerPairingState.proofsVerified);
            addTearDown(presenter.dispose);
            await showFlow(tester, presenter, locale);
            final tr = locale == 'tr';
            await tester.tap(
              find.text(tr ? 'Kodlar eşleşiyor' : 'Codes match'),
            );
            await tester.pump();
            if (role == ServerPairingRole.main) {
              await tester.tap(find.text(tr ? 'Onayla' : 'Confirm'));
              await tester.pump();
            }
            expect(facade.confirmations, [true]);
            facade.pending!.complete(
              const ServerPairingFailureResult(
                ServerPairingFailure(ServerPairingFailureCode.unavailable),
              ),
            );
            await tester.pump();
            await tester.pump();
            expect(find.byType(PairingFailureScreen), findsOneWidget);
            facade.pendingRecovery = Completer();
            await tester.tap(find.text(tr ? 'Tekrar dene' : 'Try again'));
            await tester.pump();
            final status = tr
                ? 'Bu eşleştirme adımı işleniyor…'
                : 'Processing this pairing step…';
            expect(find.byType(VerificationComparisonScreen), findsOneWidget);
            expect(find.text(status), findsOneWidget);
            expect(
              tester
                  .getSemantics(find.text(status))
                  .flagsCollection
                  .isLiveRegion,
              isTrue,
            );
            expect(find.bySemanticsLabel(status), findsOneWidget);
            expect(
              tester
                  .widget<FilledButton>(
                    find.widgetWithText(
                      FilledButton,
                      tr ? 'Kodlar eşleşiyor' : 'Codes match',
                    ),
                  )
                  .onPressed,
              isNull,
            );
            expect(
              tester
                  .widget<OutlinedButton>(
                    find.widgetWithText(
                      OutlinedButton,
                      tr ? 'Kodlar eşleşmiyor' : 'Codes don’t match',
                    ),
                  )
                  .onPressed,
              isNull,
            );
            await presenter.retry();
            expect(facade.recoveries, 1);
            expect(facade.confirmations, [true]);
            if (recoveryFails) {
              facade.pendingRecovery!.complete(
                const ServerPairingFailureResult(
                  ServerPairingFailure(ServerPairingFailureCode.unavailable),
                ),
              );
            } else {
              facade.pendingRecovery!.complete(
                ServerPairingSuccess([
                  transaction(role, ServerPairingState.comparisonConfirmed),
                ]),
              );
            }
            await tester.pump();
            await tester.pump();
            expect(find.text(status), findsNothing);
            expect(find.byType(PairingSuccessScreen), findsNothing);
            expect(facade.confirmations, [true]);
            if (recoveryFails) {
              expect(find.byType(PairingFailureScreen), findsOneWidget);
            } else {
              expect(
                find.text(
                  tr
                      ? 'Diğer telefonun doğrulaması bekleniyor.'
                      : 'Waiting for the other phone to verify.',
                ),
                findsOneWidget,
              );
            }
          },
        );
      }
    }
    for (final fails in [false, true]) {
      testWidgets(
        'Main review pending and ${fails ? 'uncertain retry' : 'success'} ($locale)',
        (tester) async {
          final facade = _Facade(ServerPairingRole.main)..pending = Completer();
          final presenter = seeded(facade, ServerPairingState.proofsVerified);
          addTearDown(presenter.dispose);
          await showFlow(
            tester,
            presenter,
            locale,
            sourceName: 'Trusted Source',
          );
          final tr = locale == 'tr';
          await tester.tap(find.text(tr ? 'Kodlar eşleşiyor' : 'Codes match'));
          await tester.pump();
          expect(find.byType(ReviewSourceScreen), findsOneWidget);
          expect(find.text('Trusted Source'), findsOneWidget);
          expect(facade.confirmations, isEmpty);
          await tester.tap(find.text(tr ? 'Onayla' : 'Confirm'));
          await tester.pump();
          final status = tr
              ? 'Bu eşleştirme adımı işleniyor…'
              : 'Processing this pairing step…';
          expect(find.byType(ReviewSourceScreen), findsOneWidget);
          expect(find.text('Trusted Source'), findsOneWidget);
          expect(find.text(status), findsOneWidget);
          expect(
            tester.getSemantics(find.text(status)).flagsCollection.isLiveRegion,
            isTrue,
          );
          expect(find.bySemanticsLabel(status), findsOneWidget);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, tr ? 'Onayla' : 'Confirm'),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(
                    TextButton,
                    tr
                        ? 'Eşleştirme güvenlik durumu'
                        : 'Pairing security status',
                  ),
                )
                .onPressed,
            isNull,
          );
          await presenter.confirmReview();
          expect(facade.confirmations, [true]);
          if (fails) {
            facade.pending!.complete(
              const ServerPairingFailureResult(
                ServerPairingFailure(ServerPairingFailureCode.unavailable),
              ),
            );
          } else {
            facade.pending!.complete(
              ServerPairingSuccess(
                transaction(
                  ServerPairingRole.main,
                  ServerPairingState.comparisonConfirmed,
                ),
              ),
            );
          }
          await tester.pump();
          await tester.pump();
          expect(find.text(status), findsNothing);
          expect(find.byType(PairingSuccessScreen), findsNothing);
          if (fails) {
            await tester.tap(find.text(tr ? 'Tekrar dene' : 'Try again'));
            await tester.pump();
            await tester.pump();
            expect(facade.recoveries, 1);
            expect(facade.confirmations, [true]);
          }
          expect(
            find.text(
              tr
                  ? 'Diğer telefonun doğrulaması bekleniyor.'
                  : 'Waiting for the other phone to verify.',
            ),
            findsOneWidget,
          );
        },
      );
    }
    for (final scenario in [
      (role: ServerPairingRole.source, matches: true),
      (role: ServerPairingRole.source, matches: false),
      (role: ServerPairingRole.main, matches: false),
    ]) {
      for (final fails in [false, true]) {
        testWidgets(
          '${scenario.role} pending ${scenario.matches} failure=$fails ($locale)',
          (tester) async {
            final facade = _Facade(scenario.role)..pending = Completer();
            final presenter = seeded(facade, ServerPairingState.proofsVerified);
            addTearDown(presenter.dispose);
            await showFlow(tester, presenter, locale);
            final tr = locale == 'tr';
            await tester.tap(
              find.text(
                scenario.matches
                    ? (tr ? 'Kodlar eşleşiyor' : 'Codes match')
                    : (tr ? 'Kodlar eşleşmiyor' : 'Codes don’t match'),
              ),
            );
            await tester.pump();
            final message = tr
                ? 'Bu eşleştirme adımı işleniyor…'
                : 'Processing this pairing step…';
            expect(find.byType(VerificationComparisonScreen), findsOneWidget);
            expect(find.text(message), findsOneWidget);
            expect(
              tester
                  .getSemantics(find.text(message))
                  .flagsCollection
                  .isLiveRegion,
              isTrue,
            );
            expect(find.bySemanticsLabel(message), findsOneWidget);
            expect(find.text('123 456'), findsOneWidget);
            expect(
              tester
                  .widget<FilledButton>(
                    find.widgetWithText(
                      FilledButton,
                      tr ? 'Kodlar eşleşiyor' : 'Codes match',
                    ),
                  )
                  .onPressed,
              isNull,
            );
            expect(
              tester
                  .widget<OutlinedButton>(
                    find.widgetWithText(
                      OutlinedButton,
                      tr ? 'Kodlar eşleşmiyor' : 'Codes don’t match',
                    ),
                  )
                  .onPressed,
              isNull,
            );
            await presenter.mismatch();
            expect(facade.confirmations, [scenario.matches]);
            if (fails) {
              facade.pending!.complete(
                const ServerPairingFailureResult(
                  ServerPairingFailure(ServerPairingFailureCode.unavailable),
                ),
              );
            } else {
              facade.pending!.complete(
                ServerPairingSuccess(
                  transaction(
                    scenario.role,
                    scenario.matches
                        ? ServerPairingState.comparisonConfirmed
                        : ServerPairingState.rejected,
                  ),
                ),
              );
            }
            await tester.pump();
            await tester.pump();
            expect(find.text(message), findsNothing);
            expect(find.byType(PairingSuccessScreen), findsNothing);
          },
        );
      }
    }
    for (final role in ServerPairingRole.values) {
      final tr = locale == 'tr';
      testWidgets('$role waiting, comparison and security status ($locale)', (
        tester,
      ) async {
        final facade = _Facade(role);
        final presenter = seeded(facade, ServerPairingState.redeemed);
        addTearDown(presenter.dispose);
        await showFlow(tester, presenter, locale);
        expect(find.byType(PairingSecurityStatusScreen), findsOneWidget);
        expect(
          find.text(
            tr
                ? 'Telefonların doğrulama bilgileri bekleniyor.'
                : 'Waiting for the phones to provide verification information.',
          ),
          findsOneWidget,
        );
        expect(find.text('123 456'), findsNothing);
        facade.nextRefresh = ServerPairingSuccess(
          transaction(role, ServerPairingState.proofsVerified),
        );
        await tester.tap(find.text(tr ? 'Tekrar kontrol et' : 'Check again'));
        await tester.pump();
        expect(find.byType(VerificationComparisonScreen), findsOneWidget);
        expect(find.text('123 456'), findsOneWidget);
        expect(find.textContaining(_privateId), findsNothing);
        expect(find.textContaining(_privateCode), findsNothing);
        await tester.tap(
          find.text(
            tr ? 'Eşleştirme güvenlik durumu' : 'Pairing security status',
          ),
        );
        await tester.pump();
        expect(
          find.text(
            tr
                ? 'Her iki telefondaki kodu karşılaştırman gerekiyor.'
                : 'Compare the code shown on both phones.',
          ),
          findsOneWidget,
        );
        expect(facade.confirmations, isEmpty);
        await tester.tap(find.text(tr ? 'Geri' : 'Back'));
        await tester.pump();
        expect(find.byType(VerificationComparisonScreen), findsOneWidget);
      });

      testWidgets('$role mismatch rejects without success ($locale)', (
        tester,
      ) async {
        final facade = _Facade(role);
        final presenter = seeded(facade, ServerPairingState.proofsVerified);
        addTearDown(presenter.dispose);
        await showFlow(tester, presenter, locale);
        await tester.tap(
          find.text(tr ? 'Kodlar eşleşmiyor' : 'Codes don’t match'),
        );
        await tester.pump();
        expect(facade.confirmations, [false]);
        expect(find.byType(PairingSuccessScreen), findsNothing);
        expect(
          find.text(tr ? 'Eşleştirme reddedildi.' : 'Pairing was rejected.'),
          findsOneWidget,
        );
        await tester.tap(
          find.text(
            tr ? 'Eşleştirme güvenlik durumu' : 'Pairing security status',
          ),
        );
        await tester.pump();
        expect(
          find.text(
            tr
                ? 'Güvenlik doğrulaması tamamlanamadı.'
                : 'The security check could not be completed.',
          ),
          findsOneWidget,
        );
      });

      testWidgets(
        '$role recovered completion shows verified and truthful next ($locale)',
        (tester) async {
          final facade = _Facade(role)
            ..recoveredTransactions = [
              transaction(role, ServerPairingState.completed),
            ];
          final presenter = PairingFlowPresenter(
            controller: ServerPairingController(facade, resumeRole: role),
            isMain: role == ServerPairingRole.main,
            clock: () => DateTime.utc(2026),
          );
          addTearDown(presenter.dispose);
          var next = 0;
          await showFlow(tester, presenter, locale, onCompleted: () => next++);
          expect(find.byType(PairingSuccessScreen), findsOneWidget);
          await tester.tap(
            find.text(
              tr ? 'Eşleştirme güvenlik durumu' : 'Pairing security status',
            ),
          );
          await tester.pump();
          expect(
            find.text(
              tr ? 'Karşılaştırma doğrulandı.' : 'The comparison was verified.',
            ),
            findsOneWidget,
          );
          await tester.tap(find.text(tr ? 'Geri' : 'Back'));
          await tester.pump();
          await tester.tap(
            find.text(
              role == ServerPairingRole.main
                  ? (tr ? 'Cihazları görüntüle' : 'View devices')
                  : (tr ? 'Devam et' : 'Continue'),
            ),
          );
          expect(next, 1);
          expect(find.textContaining(_privateId), findsNothing);
        },
      );
    }
  }
  testWidgets(
    'pending comparison completion after disposal does not update UI',
    (tester) async {
      final facade = _Facade(ServerPairingRole.source)..pending = Completer();
      final presenter = seeded(facade, ServerPairingState.proofsVerified);
      await showFlow(tester, presenter, 'en');
      await tester.tap(find.text('Codes match'));
      await tester.pump();
      expect(find.text('Processing this pairing step…'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      presenter.dispose();
      facade.pending!.complete(
        ServerPairingSuccess(
          transaction(
            ServerPairingRole.source,
            ServerPairingState.comparisonConfirmed,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disposed Main review ignores delayed completion in UI', (
    tester,
  ) async {
    final facade = _Facade(ServerPairingRole.main)..pending = Completer();
    final presenter = seeded(facade, ServerPairingState.proofsVerified);
    await showFlow(tester, presenter, 'en');
    await tester.tap(find.text('Codes match'));
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(find.text('Processing this pairing step…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    presenter.dispose();
    facade.pending!.complete(
      ServerPairingSuccess(
        transaction(
          ServerPairingRole.main,
          ServerPairingState.comparisonConfirmed,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposed uncertain recovery ignores late UI completion', (
    tester,
  ) async {
    final facade = _Facade(ServerPairingRole.main)..pending = Completer();
    final presenter = seeded(facade, ServerPairingState.proofsVerified);
    await showFlow(tester, presenter, 'en');
    await tester.tap(find.text('Codes match'));
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    facade.pending!.complete(
      const ServerPairingFailureResult(
        ServerPairingFailure(ServerPairingFailureCode.unavailable),
      ),
    );
    await tester.pump();
    await tester.pump();
    facade.pendingRecovery = Completer();
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text('Processing this pairing step…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    presenter.dispose();
    facade.pendingRecovery!.complete(
      ServerPairingSuccess([
        transaction(
          ServerPairingRole.main,
          ServerPairingState.comparisonConfirmed,
        ),
      ]),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(facade.confirmations, [true]);
  });

  testWidgets('Main review prevents duplicate confirmations while pending', (
    tester,
  ) async {
    final facade = _Facade(ServerPairingRole.main)..pending = Completer();
    final presenter = seeded(facade, ServerPairingState.proofsVerified);
    addTearDown(presenter.dispose);
    await showFlow(tester, presenter, 'en');
    await tester.tap(find.text('Codes match'));
    await tester.pump();
    expect(find.byType(ReviewSourceScreen), findsOneWidget);
    expect(find.text('Processing this pairing step…'), findsNothing);
    expect(facade.confirmations, isEmpty);
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(facade.confirmations, [true]);
    await presenter.confirmReview();
    expect(facade.confirmations, [true]);
    expect(find.byType(PairingSuccessScreen), findsNothing);
    facade.pending!.complete(
      ServerPairingSuccess(
        transaction(
          ServerPairingRole.main,
          ServerPairingState.comparisonConfirmed,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Waiting for the other phone to verify.'), findsOneWidget);
    expect(find.byType(PairingSuccessScreen), findsNothing);
  });

  testWidgets('Source confirmation waits for peer before success', (
    tester,
  ) async {
    final facade = _Facade(ServerPairingRole.source)..pending = Completer();
    final presenter = seeded(facade, ServerPairingState.proofsVerified);
    addTearDown(presenter.dispose);
    await showFlow(tester, presenter, 'en');
    await tester.tap(find.text('Codes match'));
    await tester.pump();
    expect(facade.confirmations, [true]);
    expect(find.byType(ReviewSourceScreen), findsNothing);
    expect(find.byType(PairingSuccessScreen), findsNothing);
    facade.pending!.complete(
      ServerPairingSuccess(
        transaction(
          ServerPairingRole.source,
          ServerPairingState.comparisonConfirmed,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Waiting for the other phone to verify.'), findsOneWidget);
    expect(find.byType(PairingSuccessScreen), findsNothing);
  });

  for (final role in ServerPairingRole.values) {
    testWidgets('$role server expiry is timeout despite future local clock', (
      tester,
    ) async {
      final presenter = seeded(_Facade(role), ServerPairingState.expired);
      addTearDown(presenter.dispose);
      await showFlow(tester, presenter, 'en');
      expect(find.text('Pairing timed out.'), findsOneWidget);
      expect(find.byType(PairingSuccessScreen), findsNothing);
    });
  }
  for (final role in ServerPairingRole.values) {
    testWidgets(
      '$role final confirmation quota failure opens device management',
      (tester) async {
        final facade = _Facade(role)..pending = Completer();
        final presenter = seeded(facade, ServerPairingState.proofsVerified);
        addTearDown(presenter.dispose);
        var manages = 0;
        await showFlow(tester, presenter, 'en', onManage: () => manages++);
        await tester.tap(find.text('Codes match'));
        await tester.pump();
        if (role == ServerPairingRole.main) {
          await tester.tap(find.text('Confirm'));
          await tester.pump();
        }
        facade.pending!.complete(
          const ServerPairingFailureResult(
            ServerPairingFailure(ServerPairingFailureCode.deviceLimitReached),
          ),
        );
        await tester.pump();
        expect(find.byType(PairingFailureScreen), findsOneWidget);
        expect(
          find.text('Remove an existing Source before adding a new one.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Manage devices'));
        expect(manages, 1);
        expect(find.byType(PairingSuccessScreen), findsNothing);
      },
    );
  }
  for (final role in ServerPairingRole.values) {
    testWidgets('$role unsolicited completion never displays verified', (
      tester,
    ) async {
      final presenter = seeded(_Facade(role), ServerPairingState.completed);
      addTearDown(presenter.dispose);
      await showFlow(tester, presenter, 'en');
      expect(find.byType(PairingSuccessScreen), findsNothing);
      expect(find.byType(PairingFailureScreen), findsOneWidget);
      await tester.tap(find.text('Pairing security status'));
      await tester.pump();
      expect(
        find.text('The security check could not be completed.'),
        findsOneWidget,
      );
      expect(find.text('The comparison was verified.'), findsNothing);
    });
  }
}
