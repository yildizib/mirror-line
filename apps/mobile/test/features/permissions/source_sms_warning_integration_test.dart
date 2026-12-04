import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/base/source_sms_transport_store.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/source_sms_transport_facade.dart';
import 'package:mirrorline/features/sync/service/foreground_sms_ingress_service.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AccountTokens implements AccountTokenStore {
  AccountTokenSet value = token('account-a');
  static AccountTokenSet token(String user) => AccountTokenSet(
    userId: user,
    deviceId: 'source',
    accessToken: 'a',
    refreshToken: 'r',
  );
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet token) async => value = token;
  @override
  Future<void> clear() async {}
}

class _AccountGateway implements AccountApiGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScopedAccount implements AccountSessionFacade {
  _ScopedAccount(this.tokenStore)
    : backing = AccountSessionFacade(
        gateway: _AccountGateway(),
        tokenStore: tokenStore,
      );
  @override
  final _AccountTokens tokenStore;
  final AccountSessionFacade backing;
  final changes = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get sessionChanges => changes.stream;
  @override
  Future<AuthenticatedSessionFence?> captureAuthenticatedSession({
    required String userId,
    required String deviceId,
  }) => backing.captureAuthenticatedSession(userId: userId, deviceId: deviceId);
  @override
  Future<bool> authenticatedSessionCurrent(AuthenticatedSessionFence fence) =>
      backing.authenticatedSessionCurrent(fence);
  @override
  Future<AccountResult<List<AccountDevice>>> listDevices() async =>
      AccountSuccess([
        AccountDevice(
          deviceId: 'source',
          role: 'SOURCE',
          status: 'ACTIVE',
          displayName: '',
          createdAt: DateTime.utc(2026),
        ),
      ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Prefs implements SharedPreferencesAsync {
  final values = <String, String>{};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _IngressNative implements NativeEventIngressFacade {
  final starts = <String>[];
  @override
  Future<bool> startForegroundSms(String epoch) async {
    starts.add(epoch);
    return true;
  }

  @override
  Future<void> stopForegroundSms(String epoch) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sms extends StateNotifier<List<SmsMessage>> implements SmsFacade {
  _Sms() : super([]);
  int legacySends = 0;
  int records = 0;
  Completer<void>? gate;
  @override
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? beforeSend,
  }) async {
    legacySends++;
  }

  @override
  Future<SmsMessage> recordNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
  }) async {
    records++;
    await gate?.future;
    throw StateError('record failure');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Relay implements EncryptedRelayFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _missing =
    'At least one incoming SMS could not be recorded for server forwarding. Check the current server SMS transport and consent; ask the sender to resend if needed.';
const _uncertain = 'An SMS forwarding result could not be confirmed.';
void main() {
  for (final mode in ['missing', 'failure', 'late', 'lateRoute']) {
    testWidgets('native SMS warning and owner isolation: $mode', (
      tester,
    ) async {
      final tokens = _AccountTokens();
      final account = _ScopedAccount(tokens);
      final consent = SourcePurposeConsentService(
        (_) async =>
            PurposeScope(tokens.value.userId, 'source', 'main', 'session'),
      );
      final native = _IngressNative();
      final sms = _Sms();
      final relay = _Relay();
      final pendingRoute = Completer<EncryptedRelayFacade?>();
      var routeRequested = false;
      if (mode == 'late') sms.gate = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          sourceSmsTransportFacadeProvider.overrideWithValue(
            SourceSmsTransportFacade(
              account: account,
              store: SourceSmsTransportStore(preferences: _Prefs()),
            ),
          ),
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          foregroundSmsIngressServiceProvider.overrideWith((ref) {
            final service = ForegroundSmsIngressService(
              native,
              consent,
              ref.read(sourceSmsTransportServiceProvider),
              coordinator: ForegroundSmsNativeCoordinator(native),
            );
            ref.onDispose(service.dispose);
            return service;
          }),
          smsFacadeProvider.overrideWith((_) => sms),
          encryptedRelayFacadeProvider.overrideWith((_) {
            routeRequested = true;
            if (mode == 'lateRoute') return pendingRoute.future;
            return Future.value(mode == 'missing' ? null : relay);
          }),
          permissionStatusProvider(false).overrideWith((_) async => {}),
        ],
      );
      addTearDown(() async {
        container.dispose();
        consent.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      await container
          .read(sourceSmsTransportServiceProvider)
          .select(SourceSmsTransport.server);
      consent.foreground(true);
      final ingress = container.read(foregroundSmsIngressServiceProvider)
        ..foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: RolePermissionsRoute(isMain: false)),
        ),
      );
      await tester.pumpAndSettle();
      expect(native.starts, hasLength(1));
      final work = container.read(nativeProductEventServiceProvider).dispatch(
        'onSms',
        {'ingressEpoch': native.starts.single, 'body': 'private SMS body'},
      );
      if (mode == 'lateRoute') {
        await tester.pump();
        expect(routeRequested, isTrue);
        tokens.value = _AccountTokens.token('account-b');
        account.changes.add(null);
        consent.withdraw(SourcePurpose.smsObservation);
        await container
            .read(sourceSmsTransportServiceProvider)
            .select(SourceSmsTransport.server);
        await consent.grant(SourcePurpose.smsObservation);
        await tester.pumpAndSettle();
        expect(native.starts, hasLength(2));
        pendingRoute.complete(null);
        await work;
      } else if (mode == 'late') {
        final expected = expectLater(work, throwsStateError);
        await tester.pump();
        expect(sms.records, 1);
        tokens.value = _AccountTokens.token('account-b');
        account.changes.add(null);
        consent.withdraw(SourcePurpose.smsObservation);
        await container
            .read(sourceSmsTransportServiceProvider)
            .select(SourceSmsTransport.server);
        await consent.grant(SourcePurpose.smsObservation);
        await tester.pumpAndSettle();
        expect(native.starts, hasLength(2));
        sms.gate!.complete();
        await expected;
      } else if (mode == 'failure') {
        await expectLater(work, throwsStateError);
      } else {
        await work;
      }
      await tester.pumpAndSettle();
      expect(
        find.text(_missing),
        mode == 'missing' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text(_uncertain),
        mode == 'failure' ? findsOneWidget : findsNothing,
      );
      expect(find.textContaining('private SMS body'), findsNothing);
      expect(sms.legacySends, 0);
      expect(sms.records, mode == 'failure' || mode == 'late' ? 1 : 0);
      if (mode != 'late' && mode != 'lateRoute') {
        tokens.value = _AccountTokens.token('account-b');
        account.changes.add(null);
        await tester.pumpAndSettle();
      }
      expect(find.text(_missing), findsNothing);
      expect(find.text(_uncertain), findsNothing);
      expect(ingress.preRecordUnavailable, isFalse);
      expect(ingress.outcomeUnconfirmed, isFalse);
      expect(sms.legacySends, 0);
    });
  }
}
