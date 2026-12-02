import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/settings/facade/diagnostics_facade.dart';
import 'package:mirrorline/features/settings/ui/diagnostics_screen.dart';
import 'package:mirrorline/features/settings/ui/settings_screen.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/settings/ui_service/legacy_settings_controller.dart';
import 'package:mirrorline/features/sync/facade/connection_status_facade.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailedLocaleNotifier extends LocaleNotifier {
  Locale? attempted;

  @override
  Future<bool> set(Locale? locale) async {
    attempted = locale;
    return false;
  }
}

void main() {
  late _Settings controller;
  late _Sync sync;
  late ConnectionStatusNotifier status;

  Future<void> show(
    WidgetTester tester, {
    bool paired = true,
    bool connected = false,
    bool connecting = false,
    String role = 'main',
    Future<List<Peer>>? peers,
    List<TestRunRecord>? diagnosticRecords,
    LocaleNotifier? localeNotifier,
    Future<String?>? deviceName,
    SyncRecoveryState recovery = SyncRecoveryState.normal,
    bool supported = true,
    VoidCallback? onPairDevice,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 3000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    FlutterSecureStorage.setMockInitialValues({
      'self_device_name': 'Local phone',
      'device_ed25519_public':
          'local-public-key-that-is-long-enough-for-tooltip',
    });
    status = ConnectionStatusNotifier()
      ..setLocalIp('192.168.1.3')
      ..setPeerIp('192.168.1.9')
      ..setServer(45678, true)
      ..recordBeacon('192.168.1.9')
      ..recordConnectAttempt(
        ConnectionErrorCode.connectFailed,
        errorDetail: '192.168.1.9:45678',
      );
    controller = _Settings(deviceName, supported: supported);
    sync = _Sync(connected, status);
    final peer = _peer.copyWith(
      role: role,
      publicKey: paired ? _peer.publicKey : '',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (localeNotifier != null)
            localeProvider.overrideWith((_) => localeNotifier),
          settingsControllerProvider.overrideWithValue(controller),
          legacySettingsControllerProvider.overrideWithValue(
            _LegacyActions(controller),
          ),
          syncRecoveryStateProvider.overrideWith((ref) => recovery),
          peerFacadeProvider.overrideWith((_) => _Peer(peer)),
          pairedPeersProvider.overrideWith(
            (_) => peers ?? Future.value([peer]),
          ),
          syncFacadeProvider.overrideWith((_) => sync),
          syncConnectingProvider.overrideWithValue(connecting),
          connectionStatusProvider.overrideWith((_) => status),
          if (diagnosticRecords != null)
            diagnosticsFacadeProvider.overrideWith(
              (ref) => _DiagnosticRecords(ref, diagnosticRecords),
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
          home: Scaffold(body: SettingsScreen(onPairDevice: onPairDevice)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('secure storage recovery remains available without a peer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await show(
      tester,
      paired: false,
      recovery: SyncRecoveryState.secureStorageAccessCancelled,
    );
    final retry = find.text('Retry secure storage access');
    expect(retry, findsOneWidget);
    await tester.tap(retry);
    await tester.pump();
    expect(controller.retries, 1);
  });

  testWidgets('secure storage retry is disabled during recovery', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester, paired: false, recovery: SyncRecoveryState.retrying);
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Retry secure storage access'),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Retrying secure storage access...'), findsOneWidget);
  });

  testWidgets('secure storage failure is not described as cancellation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await show(
      tester,
      paired: false,
      recovery: SyncRecoveryState.recoveryFailed,
    );
    expect(
      find.text('Secure storage access failed. Try again.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Secure storage access was cancelled. Retry to resume syncing.',
      ),
      findsNothing,
    );
    await tester.tap(find.text('Retry secure storage access'));
    await tester.pump();
    expect(controller.retries, 1);
  });

  testWidgets('unsupported system actions are disabled with explanation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester, supported: false);
    for (final title in [
      'Remove battery optimization',
      'Notification access',
      'Watched apps',
    ]) {
      final tile = tester.widget<ListTile>(
        find
            .ancestor(of: find.text(title), matching: find.byType(ListTile))
            .first,
      );
      expect(tile.onTap, isNull);
      expect(
        find.descendant(
          of: find.byWidget(tile),
          matching: find.text('Not available on this device.'),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('denied battery request does not claim success', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester);
    final title = find.text('Remove battery optimization');
    await tester.ensureVisible(title);
    await tester.tap(title);
    await tester.pump();
    expect(find.text('Permission was not granted.'), findsOneWidget);
    expect(find.text('Battery settings opened'), findsNothing);
  });

  testWidgets('legacy language selector reports a failed save', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final locale = _FailedLocaleNotifier();
    await show(tester, localeNotifier: locale);
    final selector = find.byType(DropdownButton<Locale?>);
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Türkçe').last);
    await tester.pumpAndSettle();
    expect(locale.attempted, const Locale('tr'));
    expect(
      find.text('Language preference could not be saved.'),
      findsOneWidget,
    );
    expect(tester.widget<DropdownButton<Locale?>>(selector).value, isNull);
  });

  testWidgets('test diagnostics renders fixed codes and correlation IDs', (
    tester,
  ) async {
    const correlation = '11111111-1111-4111-8111-111111111111';
    await show(
      tester,
      connected: true,
      diagnosticRecords: [
        TestRunRecord(
          type: TestEventType.call,
          timestamp: DateTime.utc(2026, 1, 1),
          delivered: true,
          correlationId: correlation,
        ),
        TestRunRecord(
          type: TestEventType.sms,
          timestamp: DateTime.utc(2026, 1, 1),
          delivered: false,
          correlationId: correlation,
        ),
      ],
    );
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    await tester.ensureVisible(find.text(l.settingsRunTests));
    await tester.tap(find.text(l.settingsRunTests));
    await tester.pumpAndSettle();
    expect(find.byType(DiagnosticsScreen), findsOneWidget);
    expect(find.text('TEST_CALL_SENT'), findsOneWidget);
    expect(find.text('TEST_SMS_QUEUED'), findsOneWidget);
    expect(find.text(correlation), findsNWidgets(2));
    expect(find.textContaining('192.168.1.'), findsNothing);
    expect(find.textContaining('45678'), findsNothing);
  });

  testWidgets('local identity is separate from paired peer and diagnostics', (
    tester,
  ) async {
    await show(tester);
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    expect(find.text('Local phone'), findsOneWidget);
    expect(controller.deviceNameReads, 1);
    expect(find.text('Remote phone'), findsNWidgets(2));
    expect(find.textContaining('192.168.1.'), findsNothing);
    expect(find.textContaining('45678'), findsNothing);
    expect(find.text(l.connStatusDisconnected), findsOneWidget);
    expect(find.textContaining(l.connErrorConnectFailed), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Tooltip && widget.message == _peer.publicKey,
      ),
      findsNothing,
    );
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pump();
    expect(controller.deleted, ['remote']);
  });

  testWidgets('device name uses controller and preserves loading fallback', (
    tester,
  ) async {
    final pending = Completer<String?>();
    await show(tester, deviceName: pending.future);
    expect(controller.deviceNameReads, 1);
    expect(find.text('Remote phone'), findsNWidgets(3));
    expect(find.text('Synthetic phone'), findsNothing);

    pending.complete('Synthetic phone');
    await tester.pump();
    await tester.pump();
    expect(find.text('Synthetic phone'), findsOneWidget);
    expect(find.text('Remote phone'), findsNWidgets(2));
  });

  for (final connecting in [false, true]) {
    testWidgets(
      'connection chip reflects ${connecting ? 'connecting' : 'online'}',
      (tester) async {
        await show(
          tester,
          connected: !connecting,
          connecting: connecting,
          role: 'source',
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(SettingsScreen)),
        );
        expect(
          find.text(
            connecting ? l.connStatusConnecting : l.connStatusConnected,
          ),
          findsOneWidget,
        );
        final button = tester.widget<TextButton>(
          find.widgetWithText(TextButton, l.settingsForceReconnect),
        );
        expect(button.onPressed == null, !connecting);
      },
    );
  }

  testWidgets('unpaired settings disables pairing without a callback', (
    tester,
  ) async {
    await show(tester, paired: false, peers: Future.value([]));
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    final pairing = find.widgetWithText(FilledButton, l.settingsPairDevice);
    expect(pairing, findsOneWidget);
    expect(tester.widget<FilledButton>(pairing).onPressed, isNull);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text(l.settingsNotPairedHint), findsNothing);
    expect(find.text(l.settingsChangeRole), findsNothing);
    expect(find.text(l.settingsNoPairedDevices), findsOneWidget);
    expect(find.text(l.settingsForceReconnect), findsNothing);
  });

  testWidgets(
    'pairing invokes its supplied callback without legacy navigation',
    (tester) async {
      var calls = 0;
      await show(tester, onPairDevice: () => calls++);
      final l = AppLocalizations.of(
        tester.element(find.byType(SettingsScreen)),
      );
      final pairing = find.widgetWithText(FilledButton, l.settingsPairDevice);
      await tester.ensureVisible(pairing);
      await tester.tap(pairing);
      await tester.pump();
      expect(calls, 1);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(l.settingsChangeRole), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
    },
  );

  testWidgets('paired-device load failures are visible', (tester) async {
    final pending = Completer<List<Peer>>();
    await show(tester, peers: pending.future);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.completeError(StateError('token-secret /Users/example/private'));
    await tester.pump();
    expect(find.textContaining('token-secret'), findsNothing);
    expect(find.textContaining('/Users/example/private'), findsNothing);
  });

  for (final connected in [true, false]) {
    testWidgets(
      'force-connect progress resolves to ${connected ? 'success' : 'failure'}',
      (tester) async {
        await show(tester);
        final l = AppLocalizations.of(
          tester.element(find.byType(SettingsScreen)),
        );
        await tester.tap(find.text(l.settingsForceReconnect));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(sync.reconnects, 1);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('DISCOVERY_CONNECTING'), findsOneWidget);
        expect(
          find.textContaining('Checking remembered endpoint'),
          findsNothing,
        );
        expect(find.textContaining('Trying endpoint'), findsNothing);
        status.logDiscovery('Candidate failed', isError: true);
        status.logDiscovery('Finished', isSuccess: connected);
        sync.publish(connected);
        status.endForceConnect();
        await tester.pump();
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(
              connected
                  ? l.settingsForceConnectDone
                  : l.settingsForceConnectFailed,
            ),
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  }
}

class _DiagnosticRecords extends DiagnosticsFacade {
  _DiagnosticRecords(super.ref, List<TestRunRecord> records) {
    state = records;
  }
}

final _peer = Peer(
  id: 'remote',
  deviceName: 'Remote phone',
  role: 'main',
  ip: '192.168.1.9',
  port: 45678,
  key: base64Encode(List<int>.filled(32, 8)),
  publicKey: 'remote-public-key-that-is-long-enough-for-tooltip',
  createdAt: DateTime.utc(2026),
);

class _Peer extends StateNotifier<Peer?> implements PeerFacade {
  _Peer(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings implements SettingsController {
  _Settings(this.deviceName, {this.supported = true});
  final Future<String?>? deviceName;
  final bool supported;
  final deleted = <String>[];
  int deviceNameReads = 0;
  int retries = 0;
  @override
  Future<void> retrySecureStorageAccess() async => retries++;
  @override
  bool get batteryOptimization => supported;
  @override
  bool get notificationAccess => supported;
  @override
  bool get installedApps => supported;
  @override
  bool get appInfoSettings => supported;
  @override
  bool get autoStartSettings => supported;
  @override
  bool get batterySaverSettings => supported;
  @override
  Future<SettingsActionResult> requestIgnoreBatteryOptimizations() async =>
      SettingsActionResult.denied;
  @override
  Future<String?> getDeviceName() async {
    deviceNameReads++;
    return deviceName ?? Future.value('Local phone');
  }

  @override
  Future<bool> hasKnownAutoStartSettings() async => true;
  @override
  Future<bool> hasKnownBatterySaverSettings() async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LegacyActions implements LegacySettingsController {
  _LegacyActions(this.settings);
  final _Settings settings;
  @override
  Future<void> deletePeer(LegacySettingsPeer peer) async =>
      settings.deleted.add(peer.id);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync(super.state, this.status);
  final ConnectionStatusNotifier status;
  int reconnects = 0;
  void publish(bool connected) => state = connected;
  @override
  Future<void> forceReconnect() async {
    reconnects++;
    status
      ..beginForceConnect()
      ..setDiscoveryState(
        DiscoveryState.connecting,
        detail: 'Checking remembered endpoint token-secret 192.168.1.9',
      )
      ..logDiscovery('Trying endpoint password-secret /Users/example/private');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
