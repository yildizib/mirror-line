import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/camera_permission_facade.dart';
import 'package:mirrorline/features/pairing/ui_service/camera_permission_controller.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';

class _Facade implements ServerPairingFacade {
  @override
  List<ServerPairingTransaction> recoveredTransactions = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ConflictFacade extends _Facade {
  _ConflictFacade(this.failure);
  final ServerPairingFailureCode failure;
  int calls = 0;
  Future<ServerPairingResult<ServerPairingTransaction>> _result() async {
    calls++;
    return ServerPairingFailureResult(ServerPairingFailure(failure));
  }

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> redeemCode(
    String code,
  ) => _result();
  @override
  Future<ServerPairingResult<ServerPairingTransaction>> redeem(
    PairingTransferPayload payload,
  ) => _result();
}

class _Presenter extends PairingFlowPresenter {
  _Presenter()
    : super(controller: ServerPairingController(_Facade()), isMain: false);

  final received = <Map<String, Object?>>[];

  @override
  Future<void> redeemQr(Map<String, Object?> payload) async {
    received.add(payload);
  }
}

class _DelayedPresenter extends _Presenter {
  final completed = Completer<void>();
  @override
  Future<void> redeemQr(Map<String, Object?> payload) async {
    received.add(payload);
    await completed.future;
  }
}

const _pairingId = '12345678-1234-4234-8234-123456789abc';
const _code = 'ABCDEFGHJK';
final _expiry = DateTime.utc(2030);

ServerPairingTransaction _transaction(ServerPairingState state) =>
    ServerPairingTransaction(
      pairingId: _pairingId,
      state: state,
      localRole: ServerPairingRole.source,
      expiresAt: _expiry,
      capacity: const PairingCapacity(current: 0, maximum: 5),
      comparison: state == ServerPairingState.proofsVerified
          ? const PairingComparisonValue('123456')
          : null,
    );

class _ServerFacade extends _Facade {
  final calls = <PairingTransferPayload>[];
  final redemption = Completer<ServerPairingResult<ServerPairingTransaction>>();
  int invalidCalls = 0;
  int cancellations = 0;

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> redeem(
    PairingTransferPayload payload,
  ) {
    calls.add(payload);
    return redemption.future;
  }

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> redeemCode(
    String code,
  ) async {
    invalidCalls++;
    return const ServerPairingFailureResult(
      ServerPairingFailure(ServerPairingFailureCode.codeInvalid),
    );
  }

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> submitProof(
    ServerPairingTransaction transaction,
  ) async =>
      ServerPairingSuccess(_transaction(ServerPairingState.proofsVerified));

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> cancel(
    ServerPairingTransaction transaction,
  ) async {
    cancellations++;
    return ServerPairingSuccess(_transaction(ServerPairingState.cancelled));
  }
}

class _ManualFacade extends _ServerFacade {
  final requests = <Completer<ServerPairingResult<ServerPairingTransaction>>>[];
  @override
  Future<ServerPairingResult<ServerPairingTransaction>> redeemCode(
    String code,
  ) {
    final request = Completer<ServerPairingResult<ServerPairingTransaction>>();
    requests.add(request);
    return request.future;
  }
}

class _MainFacade extends _Facade {
  _MainFacade(this.clock);
  final DateTime Function() clock;
  int creates = 0;
  int cancellations = 0;

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> refresh(
    ServerPairingTransaction transaction,
  ) async => ServerPairingSuccess(transaction);

  @override
  Future<ServerPairingResult<PairingEligibility>> eligibility() async =>
      const ServerPairingSuccess(
        PairingEligibility(
          capacity: PairingCapacity(current: 0, maximum: 5),
          eligible: true,
        ),
      );

  @override
  Future<ServerPairingResult<List<PairingDeviceSummary>>> devices() async =>
      const ServerPairingSuccess([]);

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> createMain() async {
    creates++;
    final expires = clock().add(const Duration(minutes: 5));
    return ServerPairingSuccess(
      ServerPairingTransaction(
        pairingId: _pairingId,
        state: ServerPairingState.created,
        localRole: ServerPairingRole.main,
        expiresAt: expires,
        capacity: const PairingCapacity(current: 0, maximum: 5),
        code: ServerPairingCodePayload(
          pairingId: _pairingId,
          code: _code,
          protocolVersion: 1,
          expiresAt: expires,
        ),
      ),
    );
  }

  @override
  Future<ServerPairingResult<ServerPairingTransaction>> cancel(
    ServerPairingTransaction transaction,
  ) async {
    cancellations++;
    return ServerPairingSuccess(
      ServerPairingTransaction(
        pairingId: transaction.pairingId,
        state: ServerPairingState.cancelled,
        localRole: ServerPairingRole.main,
        expiresAt: transaction.expiresAt,
        capacity: transaction.capacity,
      ),
    );
  }
}

class _CameraGateway implements CameraPermissionGateway {
  CameraPermissionState value = CameraPermissionState.denied;
  bool settingsResult = true;
  int opens = 0;
  @override
  Future<CameraPermissionState> status() async => value;
  @override
  Future<bool> openSettings() async {
    opens++;
    return settingsResult;
  }
}

class _DelayedCameraGateway extends _CameraGateway {
  final result = Completer<CameraPermissionState>();
  @override
  Future<CameraPermissionState> status() => result.future;
}

void main() {
  for (final locale in ['en', 'tr']) {
    for (final manual in [false, true]) {
      testWidgets(
        'already paired Source has unknown connection ($locale, manual=$manual)',
        (tester) async {
          final facade = _ConflictFacade(
            ServerPairingFailureCode.alreadyPaired,
          );
          final presenter = PairingFlowPresenter(
            controller: ServerPairingController(facade),
            isMain: false,
          );
          addTearDown(presenter.dispose);
          var removed = 0;
          var managed = 0;
          late ValueChanged<String> detect;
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
                  onManageDevices: () => managed++,
                  onRemoveConnection: () => removed++,
                  scannerBuilder: (_, callback) {
                    detect = callback;
                    return const Text('Fake camera');
                  },
                ),
              ),
            ),
          );
          final tr = locale == 'tr';
          if (manual) {
            await tester.tap(
              find.text(tr ? 'Kodu elle gir' : 'Enter code manually'),
            );
            await tester.pump();
            await tester.enterText(find.byType(TextField), _code);
            await tester.pump();
            await tester.tap(find.text(tr ? 'Onayla' : 'Confirm'));
          } else {
            detect(
              jsonEncode({
                'pairingId': _pairingId,
                'code': _code,
                'protocolVersion': 1,
              }),
            );
          }
          await tester.pump();
          await tester.pump();
          final message = tr
              ? 'Ana Telefon bağlantı durumu bilinmiyor.'
              : 'Main Phone connection status is unknown.';
          expect(facade.calls, 1);
          expect(find.byType(AlreadyPairedScreen), findsOneWidget);
          expect(find.text(message), findsOneWidget);
          expect(
            tester
                .getSemantics(find.text(message))
                .flagsCollection
                .isLiveRegion,
            isTrue,
          );
          expect(find.text(tr ? 'Etkin' : 'Active'), findsNothing);
          expect(
            find.text(tr ? 'Kullanılamıyor' : 'Unavailable'),
            findsNothing,
          );
          expect(find.text('Fake camera'), findsNothing);
          expect(removed, 0);
          expect(managed, 0);
          await tester.tap(
            find.text(
              tr ? 'Mevcut bağlantıyı kaldır' : 'Remove current connection',
            ),
          );
          expect(removed, 1);
          expect(managed, 0);
        },
      );
    }
  }
  testWidgets('late manual failure after disposal does not update UI', (
    tester,
  ) async {
    final facade = _ManualFacade();
    final presenter = PairingFlowPresenter(
      controller: ServerPairingController(facade),
      isMain: false,
    );
    addTearDown(presenter.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () {},
            onCompleted: () {},
            onManageDevices: () {},
            scannerBuilder: (_, _) => const Text('Fake camera'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Enter code manually'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), _code);
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(facade.requests, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
    facade.requests.single.complete(
      const ServerPairingFailureResult(
        ServerPairingFailure(ServerPairingFailureCode.codeInvalid),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
  for (final locale in ['en', 'tr']) {
    for (final failure in [
      ServerPairingFailureCode.codeInvalid,
      ServerPairingFailureCode.codeExpired,
      ServerPairingFailureCode.codeUsed,
    ]) {
      testWidgets('manual code $failure inline recovery ($locale)', (
        tester,
      ) async {
        final facade = _ManualFacade();
        final presenter = PairingFlowPresenter(
          controller: ServerPairingController(facade),
          isMain: false,
          clock: () => DateTime.utc(2026),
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
                scannerBuilder: (_, _) => const Text('Fake camera'),
              ),
            ),
          ),
        );
        await tester.tap(
          find.text(locale == 'tr' ? 'Kodu elle gir' : 'Enter code manually'),
        );
        await tester.pump();
        await tester.enterText(find.byType(TextField), _code);
        await tester.pump();
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.focusNode.hasFocus, isTrue);
        await tester.tap(find.text(locale == 'tr' ? 'Onayla' : 'Confirm'));
        await tester.pump();
        expect(facade.requests, hasLength(1));
        expect(
          tester.widget<TextField>(find.byType(TextField)).readOnly,
          isTrue,
        );
        facade.requests.first.complete(
          ServerPairingFailureResult(ServerPairingFailure(failure)),
        );
        await tester.pump();
        await tester.pump();
        final message = switch (failure) {
          ServerPairingFailureCode.codeExpired =>
            locale == 'tr'
                ? 'Kodun süresi doldu. Ana Telefonda yeni bir kod oluşturulmasını iste.'
                : 'This code has expired. Ask the Main Phone to generate a new code.',
          ServerPairingFailureCode.codeUsed =>
            locale == 'tr'
                ? 'Bu kod zaten kullanıldı. Ana Telefonda yeni bir kod oluşturulmasını iste.'
                : 'This code has already been used. Ask the Main Phone to generate a new code.',
          _ =>
            locale == 'tr'
                ? 'Kod geçersiz. Kodu kontrol edip tekrar dene.'
                : 'This code is invalid. Check it and try again.',
        };
        expect(find.text(message), findsOneWidget);
        expect(find.byType(AlreadyPairedScreen), findsNothing);
        expect(
          tester.getTopLeft(find.text(message)).dy,
          greaterThan(tester.getBottomLeft(find.byType(TextField)).dy),
        );
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.liveRegion == true &&
                w.properties.label == message,
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          _code,
        );
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
        );
        await tester.enterText(find.byType(TextField), 'ABCDEFGHJM');
        await tester.pump();
        expect(find.text(message), findsNothing);
        expect(facade.requests, hasLength(1));
        await tester.tap(find.text(locale == 'tr' ? 'Onayla' : 'Confirm'));
        await tester.pump();
        expect(facade.requests, hasLength(2));
        facade.requests.last.complete(
          ServerPairingSuccess(_transaction(ServerPairingState.redeemed)),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.text(
            locale == 'tr' ? 'Kodları karşılaştır' : 'Compare the codes',
          ),
          findsOneWidget,
        );
      });
    }
  }
  testWidgets(
    'in-flight old presenter completion cannot alter replacement scanner',
    (tester) async {
      final old = _DelayedPresenter();
      final replacement = _Presenter();
      addTearDown(old.dispose);
      addTearDown(replacement.dispose);
      late ValueChanged<String> detect;
      Widget app(PairingFlowPresenter presenter) => ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () {},
            onCompleted: () {},
            onManageDevices: () {},
            scannerBuilder: (_, callback) {
              detect = callback;
              return const Text('Fake camera');
            },
          ),
        ),
      );
      await tester.pumpWidget(app(old));
      detect('{}');
      await tester.pump();
      expect(old.received, hasLength(1));
      await tester.pumpWidget(app(replacement));
      old.completed.complete();
      await tester.pump();
      expect(find.text('Fake camera'), findsOneWidget);
      expect(find.text('Scan again'), findsNothing);
      detect('{}');
      await tester.pump();
      expect(replacement.received, hasLength(1));
    },
  );

  testWidgets('in-flight scanner completion after disposal is ignored by UI', (
    tester,
  ) async {
    final presenter = _DelayedPresenter();
    addTearDown(presenter.dispose);
    late ValueChanged<String> detect;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () {},
            onCompleted: () {},
            onManageDevices: () {},
            scannerBuilder: (_, callback) {
              detect = callback;
              return const Text('Fake camera');
            },
          ),
        ),
      ),
    );
    detect('{}');
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    presenter.completed.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('late camera refresh cannot reset a new scanner error', (
    tester,
  ) async {
    final camera = _DelayedCameraGateway();
    final presenter = _Presenter();
    addTearDown(presenter.dispose);
    late ValueChanged<bool> error;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cameraPermissionFacadeProvider.overrideWithValue(
            CameraPermissionFacade(camera),
          ),
        ],
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () {},
            onCompleted: () {},
            onManageDevices: () {},
            scannerWithErrorBuilder: (_, detect, onError) {
              error = onError;
              return const Text('Fake camera');
            },
          ),
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.tap(find.text('Enter code manually'));
    await tester.pump();
    await tester.tap(find.text('Scan QR code'));
    await tester.pump();
    error(true);
    await tester.pump();
    camera.result.complete(CameraPermissionState.granted);
    await tester.pump();
    await tester.pump();
    expect(find.text('Fake camera'), findsNothing);
  });
  for (final locale in ['en', 'tr']) {
    testWidgets(
      'stale scanner callbacks cannot affect a later visit ($locale)',
      (tester) async {
        final camera = _CameraGateway();
        final first = _Presenter();
        final second = _Presenter();
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        final detects = <ValueChanged<String>>[];
        final errors = <ValueChanged<bool>>[];
        Widget app(PairingFlowPresenter presenter) => ProviderScope(
          overrides: [
            cameraPermissionFacadeProvider.overrideWithValue(
              CameraPermissionFacade(camera),
            ),
          ],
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
              scannerWithErrorBuilder: (_, detect, error) {
                detects.add(detect);
                errors.add(error);
                return const Text('Fake camera');
              },
            ),
          ),
        );
        await tester.pumpWidget(app(first));
        final oldDetect = detects.last;
        final oldError = errors.last;
        await tester.tap(
          find.text(locale == 'tr' ? 'Kodu elle gir' : 'Enter code manually'),
        );
        await tester.pump();
        await tester.tap(
          find.text(locale == 'tr' ? 'QR kodu tara' : 'Scan QR code'),
        );
        await tester.pump();
        oldDetect('{}');
        oldError(false);
        await tester.pump();
        expect(first.received, isEmpty);
        expect(find.text('Fake camera'), findsOneWidget);
        final beforeRetryDetect = detects.last;
        final beforeRetryError = errors.last;
        beforeRetryError(true);
        await tester.pump();
        await tester.pump();
        await tester.tap(
          find.text(locale == 'tr' ? 'Kameraya izin ver' : 'Allow camera'),
        );
        await tester.pump();
        beforeRetryDetect('{}');
        beforeRetryError(false);
        await tester.pump();
        expect(first.received, isEmpty);
        expect(find.text('Fake camera'), findsOneWidget);
        final replacedDetect = detects.last;
        final replacedError = errors.last;
        await tester.pumpWidget(app(second));
        replacedDetect('{}');
        replacedError(false);
        await tester.pump();
        expect(second.received, isEmpty);
        expect(find.text('Fake camera'), findsOneWidget);
        final current = detects.last;
        current('{}');
        current('{}');
        await tester.pump();
        expect(second.received, hasLength(1));
        await tester.pumpWidget(const SizedBox.shrink());
        current('{}');
        replacedError(false);
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final locale in ['en', 'tr']) {
    testWidgets('Main creates, refreshes, expires and cancels code ($locale)', (
      tester,
    ) async {
      var now = DateTime.utc(2026);
      final facade = _MainFacade(() => now);
      final presenter = PairingFlowPresenter(
        controller: ServerPairingController(facade),
        isMain: true,
        clock: () => now,
      );
      addTearDown(presenter.dispose);
      var exited = false;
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
              onExit: () => exited = true,
              onCompleted: () {},
              onManageDevices: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final tr = locale == 'tr';
      await tester.tap(
        find.text(tr ? 'Kaynak Telefon ekle' : 'Add Source Phone'),
      );
      await tester.pump();
      expect(
        find.text(
          tr ? 'Kaynak Telefonunu hazırla' : 'Get your Source Phone ready',
        ),
        findsOneWidget,
      );
      expect(facade.creates, 0);
      await tester.tap(find.text(tr ? 'Onayla' : 'Confirm'));
      await tester.pump();
      expect(facade.creates, 1);
      expect(presenter.transferCode, _code);
      await tester.tap(
        find.text(tr ? 'Yeni kod oluştur' : 'Generate new code'),
      );
      await tester.pump();
      await tester.pump();
      expect(facade.cancellations, 1);
      expect(facade.creates, 2);
      now = now.add(const Duration(minutes: 3, seconds: 59));
      await tester.pump(const Duration(seconds: 1));
      final warning = tr
          ? 'Kodun süresi yakında dolacak.'
          : 'The code expires soon.';
      expect(find.text(warning), findsNothing);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(warning), findsOneWidget);
      expect(
        find.text(tr ? 'Kod 1:00 içinde sona erecek' : 'Code expires in 1:00'),
        findsOneWidget,
      );
      final live = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.liveRegion == true &&
            widget.properties.label == warning,
      );
      expect(live, findsOneWidget);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(live, findsOneWidget);
      expect(
        find.text(tr ? 'Kod 0:59 içinde sona erecek' : 'Code expires in 0:59'),
        findsOneWidget,
      );
      now = now.add(const Duration(seconds: 59));
      await tester.pump(const Duration(seconds: 1));
      expect(presenter.expired, isTrue);
      expect(presenter.transferCode, isNull);
      expect(find.text(warning), findsNothing);
      expect(presenter.qrPayload, isNull);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('ABCDE FGHJK'), findsNothing);
      await tester.tap(
        find.text(tr ? 'Yeni kod oluştur' : 'Generate new code'),
      );
      await tester.pump();
      expect(facade.creates, 3);
      await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
      await tester.pump();
      expect(facade.cancellations, 2);
      expect(exited, isTrue);
    });
  }

  testWidgets('real presenter validates, retries, and redeems a server QR', (
    tester,
  ) async {
    final facade = _ServerFacade();
    final presenter = PairingFlowPresenter(
      controller: ServerPairingController(facade),
      isMain: false,
      clock: () => DateTime.utc(2026),
    );
    addTearDown(presenter.dispose);
    late ValueChanged<String> detect;
    var exited = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () => exited = true,
            onCompleted: () {},
            onManageDevices: () {},
            scannerBuilder: (context, callback) {
              detect = callback;
              return const Text('Fake camera');
            },
          ),
        ),
      ),
    );
    expect(find.text('Fake camera'), findsOneWidget);
    final oldScanner = detect;
    detect('{"ip":"192.0.2.1","port":1234}');
    await tester.pump();
    expect(facade.calls, isEmpty);
    expect(facade.invalidCalls, 1);
    expect(find.textContaining('192.0.2.1'), findsNothing);
    expect(find.text('Scan again'), findsOneWidget);
    await tester.tap(find.text('Scan again'));
    await tester.pump();
    oldScanner(
      '{"pairingId":"$_pairingId","code":"$_code","protocolVersion":1}',
    );
    await tester.pump();
    expect(facade.calls, isEmpty);
    final raw = jsonEncode({
      'pairingId': _pairingId,
      'code': _code,
      'protocolVersion': 1,
    });
    detect(raw);
    detect(raw);
    await tester.pump();
    expect(facade.calls, hasLength(1));
    expect(facade.calls.single.isValid, isTrue);
    expect(facade.calls.single.toQrPayload(), jsonDecode(raw));
    expect(find.text('Fake camera'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    facade.redemption.complete(
      ServerPairingSuccess(_transaction(ServerPairingState.redeemed)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Compare the codes'), findsOneWidget);
    expect(find.text('Codes match'), findsOneWidget);
    expect(find.textContaining(_pairingId), findsNothing);
    expect(find.textContaining(_code), findsNothing);
    expect(exited, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(facade.cancellations, 1);
    expect(exited, isTrue);
  });

  for (final locale in ['en', 'tr']) {
    testWidgets(
      'scanner denied settings return and unavailable fallback ($locale)',
      (tester) async {
        final camera = _CameraGateway();
        final presenter = _Presenter();
        addTearDown(presenter.dispose);
        late ValueChanged<bool> error;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cameraPermissionFacadeProvider.overrideWithValue(
                CameraPermissionFacade(camera),
              ),
            ],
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
                scannerWithErrorBuilder: (context, onDetected, onError) {
                  error = onError;
                  return const Text('Fake camera');
                },
              ),
            ),
          ),
        );
        final tr = locale == 'tr';
        error(true);
        await tester.pump();
        await tester.pump();
        expect(
          find.text(tr ? 'Kameraya izin ver' : 'Allow camera'),
          findsOneWidget,
        );
        await tester.tap(find.text(tr ? 'Kameraya izin ver' : 'Allow camera'));
        await tester.pump();
        camera.value = CameraPermissionState.permanentlyDenied;
        error(true);
        await tester.pump();
        await tester.pump();
        expect(find.text(tr ? 'Ayarları aç' : 'Open Settings'), findsOneWidget);
        await tester.tap(find.text(tr ? 'Ayarları aç' : 'Open Settings'));
        await tester.pump();
        expect(camera.opens, 1);
        camera.value = CameraPermissionState.granted;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump();
        expect(find.text('Fake camera'), findsOneWidget);
        error(false);
        await tester.pump();
        expect(
          find.text(
            tr
                ? 'Tarayıcı bu cihazda kullanılamıyor.'
                : 'The scanner is unavailable on this device.',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.text(tr ? 'Kodu elle gir' : 'Enter code manually'),
        );
        await tester.pump();
        expect(
          find.text(tr ? 'Eşleştirme kodu' : 'Pairing code'),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('expired scanned QR reaches safe recovery without trust', (
    tester,
  ) async {
    final facade = _ServerFacade();
    final presenter = PairingFlowPresenter(
      controller: ServerPairingController(facade),
      isMain: false,
      clock: () => DateTime.utc(2026),
    );
    addTearDown(presenter.dispose);
    late ValueChanged<String> detect;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () {},
            onCompleted: () {},
            onManageDevices: () {},
            scannerBuilder: (context, callback) {
              detect = callback;
              return const Text('Fake camera');
            },
          ),
        ),
      ),
    );
    detect(
      jsonEncode({
        'pairingId': _pairingId,
        'code': _code,
        'protocolVersion': 1,
      }),
    );
    await tester.pump();
    facade.redemption.complete(
      const ServerPairingFailureResult(
        ServerPairingFailure(ServerPairingFailureCode.codeExpired),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Ask the Main Phone to generate a new code.'),
      findsOneWidget,
    );
    expect(find.textContaining(_code), findsNothing);
    expect(find.textContaining(_pairingId), findsNothing);
    expect(find.text('Codes match'), findsNothing);
    expect(facade.calls, hasLength(1));
    await tester.tap(find.text('Scan again'));
    await tester.pump();
    expect(find.text('Fake camera'), findsOneWidget);
    expect(facade.calls, hasLength(1));
  });

  testWidgets('scanner route forwards scans once and keeps manual and back', (
    tester,
  ) async {
    final presenter = _Presenter();
    addTearDown(presenter.dispose);
    late ValueChanged<String> detect;
    var exited = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ApprovedPairingFlow(
            presenter: presenter,
            onExit: () => exited = true,
            onCompleted: () {},
            onManageDevices: () {},
            scannerBuilder: (context, callback) {
              detect = callback;
              return const Text('Fake camera');
            },
          ),
        ),
      ),
    );
    expect(find.text('Fake camera'), findsOneWidget);
    detect('{"privateKey":"secret"}');
    detect('{"privateKey":"secret"}');
    await tester.pump();
    expect(presenter.received, hasLength(1));
    expect(presenter.received.single, {'privateKey': 'secret'});
    expect(find.textContaining('secret'), findsNothing);
    expect(
      find.text(
        'This code is invalid or expired. Generate a new code on the Main Phone.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Enter code manually'));
    await tester.pump();
    expect(find.text('Pairing code'), findsOneWidget);
    expect(exited, isFalse);
    await tester.tap(find.text('Scan QR code'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Pairing code'), findsOneWidget);
    expect(exited, isFalse);
  });
}
