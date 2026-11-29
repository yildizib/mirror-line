import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';

class _Facade implements ServerPairingFacade {
  @override
  List<ServerPairingTransaction> recoveredTransactions = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

void main() {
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
      MaterialApp(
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
    );
    await tester.tap(find.text('Scan QR code'));
    await tester.pump();
    detect('{"ip":"192.0.2.1","port":1234}');
    await tester.pump();
    expect(facade.calls, isEmpty);
    expect(facade.invalidCalls, 1);
    expect(find.textContaining('192.0.2.1'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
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

  testWidgets('scanner route forwards scans once and keeps manual and back', (
    tester,
  ) async {
    final presenter = _Presenter();
    addTearDown(presenter.dispose);
    late ValueChanged<String> detect;
    var exited = false;
    await tester.pumpWidget(
      MaterialApp(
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
    );
    await tester.tap(find.text('Scan QR code'));
    await tester.pump();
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
