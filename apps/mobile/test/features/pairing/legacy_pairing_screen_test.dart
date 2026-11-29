import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/pairing/domain/local_pairing_identity.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/pairing/facade/pairing_facade.dart';
import 'package:mirrorline/features/pairing/ui/pairing_screen.dart';
import 'package:mirrorline/features/pairing/ui/role_selection_screen.dart';
import 'package:mirrorline/features/pairing/ui/widgets/qr_display.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_controller.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/socket_manager.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

void main() {
  late _Pairing pairing;
  late _Controller controller;
  late _Sync sync;

  Future<void> show(
    WidgetTester tester, {
    bool hasPeer = true,
    bool hasIdentity = true,
    PairingState state = const PairingState(),
  }) async {
    pairing = _Pairing(state);
    controller = _Controller(pairing);
    sync = _Sync();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pairingFacadeProvider.overrideWith((_) => pairing),
          peerFacadeProvider.overrideWith((_) => _Peer(hasPeer ? _peer : null)),
          syncFacadeProvider.overrideWith((_) => sync),
          pairingControllerProvider.overrideWithValue(controller),
          localPairingIdentityProvider.overrideWith(
            (_, _) async => hasIdentity ? _identity : null,
          ),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const PairingScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  Future<void> scanTab(WidgetTester tester) async {
    await tester.tap(find.byType(Tab).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  Future<void> startScanner(WidgetTester tester) async {
    await scanTab(tester);
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    await tester.tap(find.text(l.pairingStartScan));
    await tester.pump();
  }

  testWidgets('QR advertises local identity rather than stored remote peer', (
    tester,
  ) async {
    await show(tester);
    expect(sync.ipRefreshes, 1);
    expect(
      tester.widget<QrDisplay>(find.byType(QrDisplay)).data,
      _identity.qrData,
    );
    expect(find.text(_identity.verificationCode), findsOneWidget);
    expect(_identity.qrData, isNot(contains(_peer.ip)));
  });

  testWidgets('unconfigured device offers role selection before pairing', (
    tester,
  ) async {
    await show(tester, hasPeer: false);
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    expect(find.text(l.pairingSelectRoleFirst), findsOneWidget);
    await tester.tap(find.text(l.pairingSelectRoleButton));
    await tester.pumpAndSettle();
    expect(find.byType(RoleSelectionScreen), findsOneWidget);
  });

  testWidgets('QR waits for identity and finalization is visible', (
    tester,
  ) async {
    await show(tester, hasIdentity: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await show(tester, state: const PairingState(isFinalizing: true));
    expect(find.byType(QrDisplay), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('waiting shows verification code and cancel resets handshake', (
    tester,
  ) async {
    await show(
      tester,
      state: const PairingState(
        isWaitingForAccept: true,
        remoteDeviceName: 'Other phone',
        verificationCode: '654321',
      ),
    );
    await scanTab(tester);
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    expect(find.text('654321'), findsOneWidget);
    expect(find.text(l.pairingWaiting('Other phone')), findsOneWidget);
    await tester.tap(find.text(l.pairingCancel));
    await tester.pump();
    expect(pairing.resets, 1);
    expect(find.text(l.pairingStartScan), findsOneWidget);
  });

  testWidgets(
    'failed handshake shows error and retry restores scanner action',
    (tester) async {
      await show(
        tester,
        state: const PairingState(errorCode: PairingErrorCode.ackTimeout),
      );
      await scanTab(tester);
      final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
      expect(find.text(l.pairingErrorAckTimeout), findsOneWidget);
      await tester.tap(find.text(l.pairingRetry));
      await tester.pump();
      expect(pairing.resets, 1);
      expect(find.text(l.pairingStartScan), findsOneWidget);
    },
  );

  testWidgets('incoming confirm stays busy until service resolves failure', (
    tester,
  ) async {
    await show(
      tester,
      state: const PairingState(
        isShowingRequest: true,
        remoteDeviceName: 'Remote',
        verificationCode: '111222',
      ),
    );
    controller.acceptGate = Completer<bool>();
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    expect(find.text(l.pairingRequestTitle), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, l.pairingConfirm));
    await tester.pump();
    final dialog = find.byType(AlertDialog);
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(of: dialog, matching: find.byType(FilledButton)),
          )
          .onPressed,
      isNull,
    );
    expect(controller.accepts, 1);
    pairing.publish(const PairingState(errorCode: PairingErrorCode.ackTimeout));
    controller.acceptGate!.complete(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(l.pairingErrorAckTimeout), findsWidgets);
  });

  testWidgets('incoming reject calls service and dismisses request', (
    tester,
  ) async {
    await show(tester, state: const PairingState(isShowingRequest: true));
    sync.liveSocket = _Socket();
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    await tester.tap(find.text(l.pairingReject));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(pairing.rejects, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('malformed scanned data fails before any pairing request', (
    tester,
  ) async {
    await show(tester);
    await startScanner(tester);
    final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
    scanner.onDetect!(
      const BarcodeCapture(barcodes: [Barcode(rawValue: 'invalid')]),
    );
    await tester.pump();
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    expect(find.text(l.pairingInvalidQr), findsOneWidget);
    expect(controller.sent, isEmpty);
    expect(find.byType(MobileScanner), findsNothing);
  });

  testWidgets('scanner confirmation can cancel without sending credentials', (
    tester,
  ) async {
    await show(tester);
    await startScanner(tester);
    tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
      BarcodeCapture(barcodes: [Barcode(rawValue: _identity.qrData)]),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(l.pairingCancel),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.sent, isEmpty);
    expect(find.byType(MobileScanner), findsNothing);
  });

  for (final fields in [4, 6, 7]) {
    testWidgets(
      'confirmed $fields-field QR passes parsed identity to service',
      (tester) async {
        await show(tester);
        await startScanner(tester);
        final values = [
          'scanned-id',
          '192.168.1.7',
          '45679',
          _key,
          'Scanned phone',
          'source',
          'scanned-public-key',
        ];
        tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
          BarcodeCapture(
            barcodes: [Barcode(rawValue: values.take(fields).join('|'))],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final l = AppLocalizations.of(
          tester.element(find.byType(PairingScreen)),
        );
        await tester.tap(find.widgetWithText(FilledButton, l.pairingConfirm));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(controller.sent, ['scanned-id']);
        expect(controller.lastRequest, {
          'ip': '192.168.1.7',
          'port': 45679,
          'key': _key,
          'name': fields == 4 ? l.pairingUnknownDevice : 'Scanned phone',
          'publicKey': fields == 7 ? 'scanned-public-key' : '',
          'myIp': '',
        });
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(MobileScanner), findsNothing);
        expect(find.text(l.pairingErrorRejected), findsOneWidget);
      },
    );
  }

  testWidgets('valid scan without local role never starts a handshake', (
    tester,
  ) async {
    await show(tester, hasPeer: false);
    await startScanner(tester);
    tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
      BarcodeCapture(barcodes: [Barcode(rawValue: _identity.qrData)]),
    );
    await tester.pump();
    final l = AppLocalizations.of(tester.element(find.byType(PairingScreen)));
    expect(find.text(l.pairingSelectRoleFirst), findsOneWidget);
    expect(controller.sent, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });
}

final _key = base64Encode(List<int>.filled(32, 7));
final _identity = LocalPairingIdentity(
  id: 'local-id',
  deviceName: 'My phone',
  role: 'main',
  publicKey: 'local-public-key',
  ip: '192.168.1.3',
  port: 45678,
  keyBase64: _key,
);
final _peer = Peer(
  id: 'remote-id',
  deviceName: 'Remote phone',
  role: 'main',
  ip: '192.168.1.9',
  port: 45678,
  key: _key,
  publicKey: 'remote-public-key',
  createdAt: DateTime.utc(2026),
);

class _Peer extends StateNotifier<Peer?> implements PeerFacade {
  _Peer(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Pairing extends StateNotifier<PairingState> implements PairingFacade {
  _Pairing(super.state);
  int resets = 0, rejects = 0;
  void publish(PairingState value) => state = value;
  @override
  void reset() {
    resets++;
    state = const PairingState();
  }

  @override
  Future<void> rejectRequest({required SocketManager socketManager}) async {
    rejects++;
    state = const PairingState();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync() : super(false);
  int ipRefreshes = 0;
  SocketManager? liveSocket;
  @override
  SocketManager? get socketManager => liveSocket;
  @override
  Future<void> updateLocalIp() async => ipRefreshes++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Socket implements SocketManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller implements PairingController {
  _Controller(this.pairing);
  final _Pairing pairing;
  Completer<bool>? acceptGate;
  int accepts = 0;
  final sent = <String>[];
  Map<String, Object>? lastRequest;
  @override
  Future<bool> acceptPairingRequest() async {
    accepts++;
    return acceptGate?.future ?? Future.value(false);
  }

  @override
  Future<void> sendPairingRequest({
    required String scannedId,
    required String scannedIp,
    required int scannedPort,
    required String scannedKeyBase64,
    required String scannedDeviceName,
    required String scannedPublicKey,
    required String myIp,
  }) async {
    sent.add(scannedId);
    lastRequest = {
      'ip': scannedIp,
      'port': scannedPort,
      'key': scannedKeyBase64,
      'name': scannedDeviceName,
      'publicKey': scannedPublicKey,
      'myIp': myIp,
    };
    pairing.publish(const PairingState(errorCode: PairingErrorCode.rejected));
  }
}
