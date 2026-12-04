import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/sync/base/source_sms_transport_store.dart';
import 'package:mirrorline/features/sync/facade/source_sms_transport_facade.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/facade/verified_product_event.dart';
import 'package:mirrorline/features/sync/service/verified_product_event_service.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/features/sync/service/foreground_notification_consent_service.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_native_route_service.dart';
import 'package:mirrorline/features/sync/service/foreground_sms_ingress_service.dart';
import 'package:mirrorline/features/sync/service/source_call_transport_service.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';
import 'package:mirrorline/features/sync/base/source_call_transport_store.dart';
import 'package:mirrorline/features/sync/facade/source_call_transport_facade.dart';
import 'package:mirrorline/features/sync/service/source_call_server_route_service.dart';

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

class _NoTokens implements AccountTokenStore {
  @override
  Future<AccountTokenSet?> read() async => null;
  @override
  Future<void> write(AccountTokenSet token) async {}
  @override
  Future<void> clear() async {}
}

class _CallServer implements SourceCallServerRouteService {
  int sends = 0;
  bool fail = false;
  @override
  Future<void> send(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
    required bool Function() current,
  }) async {
    if (!current()) throw StateError('stale');
    sends++;
    if (fail) throw StateError('unconfirmed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync() : super(false);
  @override
  bool get isSource => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CallSelection implements SourceCallTransportService {
  @override
  int get generation => 0;
  @override
  bool current(int generation) => true;
  @override
  Future<SourceCallTransport?> readLocal() async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Calls extends StateNotifier<List<CallEvent>> implements CallFacade {
  _Calls(this.events) : super([]);
  final List<String> events;
  @override
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? beforeSend,
  }) async => events.add('call:${data['id']}');
  @override
  Future<void> handleNativeEventGuarded(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required bool Function() current,
  }) async {
    if (current()) events.add('call:${data['id']}');
  }

  @override
  Future<void> handleVerifiedEvent(
    String type,
    Map<String, dynamic> payload,
    String messageId,
    String encryptedPayload,
    DateTime receivedAt,
  ) async {
    events.add(
      'call:$type:$messageId:$encryptedPayload:${payload['value']}:${receivedAt.year}',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sms extends StateNotifier<List<SmsMessage>> implements SmsFacade {
  _Sms(this.events) : super([]);
  final List<String> events;
  @override
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? beforeSend,
  }) async => events.add('sms:${data['id']}');
  @override
  Future<SmsMessage> recordNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
  }) async {
    events.add('record:${data['id']}');
    return SmsMessage(
      id: id,
      threadId: '',
      address: '',
      body: '',
      encrypted: '',
      direction: 'incoming',
      status: 'received',
      timestamp: now,
      createdAt: now,
    );
  }

  @override
  Future<void> handleVerifiedEvent(
    String type,
    Map<String, dynamic> payload,
    String messageId,
    String encryptedPayload,
    DateTime receivedAt,
  ) async {
    events.add(
      'sms:$type:$messageId:$encryptedPayload:${payload['value']}:${receivedAt.year}',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Selection implements SourceSmsTransportService {
  SourceSmsTransport? value = SourceSmsTransport.legacy;
  bool fail = false;
  int revision = 0;
  Completer<SourceSmsTransport?>? pending;
  final changes = StreamController<void>.broadcast(sync: true);
  final sessions = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get selectionChanges => changes.stream;
  @override
  Stream<void> get sessionChanges => sessions.stream;
  @override
  bool get isChanging => false;
  @override
  int get generation => revision;
  @override
  bool current(int generation) => generation == revision;
  @override
  Future<SourceSmsTransport?> read() async {
    if (fail) throw StateError('selection unavailable');
    return pending?.future ?? value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Ingress implements ForegroundSmsIngressService {
  _Ingress(this.consent);
  final SourcePurposeConsentService consent;
  int warnings = 0;
  int outcomes = 0;
  @override
  void reportOutcomeUnconfirmed(
    String epoch,
    CapturedSourcePurposeLease lease,
  ) {
    if (eventCurrent(epoch, lease)) outcomes++;
  }

  @override
  void reportPreRecordUnavailable(
    String epoch,
    CapturedSourcePurposeLease lease,
  ) {
    if (eventCurrent(epoch, lease)) warnings++;
  }

  @override
  CapturedSourcePurposeLease? leaseForEvent(Object? epoch) =>
      epoch == 'active' ? consent.capture(SourcePurpose.smsObservation) : null;
  @override
  bool eventCurrent(String epoch, CapturedSourcePurposeLease lease) =>
      epoch == 'active' && consent.capturedInMemoryCurrent(lease);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ServerRoute implements SourceSmsNativeRouteService {
  int sends = 0;
  bool fail = false;
  Completer<void>? gate;
  @override
  Future<void> send(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
    required bool Function() current,
  }) async {
    sends++;
    await gate?.future;
    if (fail) throw StateError('send failed');
  }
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

class _Notifications extends StateNotifier<List<NotificationEvent>>
    implements NotificationFacade {
  _Notifications(this.events) : super([]);
  final List<String> events;
  Completer<void>? gate;
  Completer<void>? entered;
  @override
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    Future<void> Function(Map<dynamic, dynamic>)? encryptedRelay,
  }) async {
    events.add('notification:${data['id']}');
    entered?.complete();
    await gate?.future;
    if (encryptedRelay != null) await encryptedRelay(data);
  }

  @override
  Future<void> handleVerifiedEvent(
    String type,
    Map<String, dynamic> payload,
    String messageId,
    String encryptedPayload,
    DateTime receivedAt,
  ) async {
    events.add(
      'notification:$type:$messageId:$encryptedPayload:${payload['value']}:${receivedAt.year}',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Coordinator implements NotificationRelayCoordinator {
  int calls = 0;
  @override
  Future<void> sendCaptured(
    Map<dynamic, dynamic> native, {
    required int expectedGeneration,
  }) async {
    calls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'verified product service dispatches typed metadata to each facade',
    () async {
      final events = <String>[];
      final container = ProviderContainer(
        overrides: [
          verifiedProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(verifiedProductEventServiceProvider).dispatch,
          ),
          callFacadeProvider.overrideWith((_) => _Calls(events)),
          smsFacadeProvider.overrideWith((_) => _Sms(events)),
          notificationFacadeProvider.overrideWith(
            (_) => _Notifications(events),
          ),
        ],
      );
      addTearDown(container.dispose);
      final dispatch = container.read(verifiedProductEventDispatcherProvider);
      for (final kind in VerifiedProductKind.values) {
        await dispatch(
          VerifiedProductEvent(
            kind: kind,
            type: 'event',
            payload: {'value': 7},
            messageId: 'id',
            encryptedPayload: 'cipher',
            receivedAt: DateTime.utc(2026),
          ),
        );
      }
      expect(events, [
        'call:event:id:cipher:7:2026',
        'sms:event:id:cipher:7:2026',
        'notification:event:id:cipher:7:2026',
      ]);
    },
  );

  test('unwired verified dispatcher fails explicitly', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final event = VerifiedProductEvent(
      kind: VerifiedProductKind.call,
      type: 'event',
      payload: const {},
      messageId: 'id',
      encryptedPayload: 'cipher',
      receivedAt: DateTime.utc(2026),
    );
    await expectLater(
      container.read(verifiedProductEventDispatcherProvider)(event),
      throwsStateError,
    );
  });

  test('unwired product dispatcher fails explicitly', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await expectLater(
      container.read(nativeProductEventDispatcherProvider)('onCall', {}),
      throwsStateError,
    );
  });

  test(
    'production call dispatcher keeps signed-out tokenless legacy behavior',
    () async {
      final events = <String>[];
      final account = AccountSessionFacade(
        gateway: _AccountGateway(),
        tokenStore: _NoTokens(),
      );
      final selection = SourceCallTransportService(
        SourceCallTransportFacade(
          account: account,
          store: SourceCallTransportStore(preferences: _Prefs()),
        ),
      );
      final consent = SourcePurposeConsentService((_) async => null);
      final container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          sourceCallTransportServiceProvider.overrideWithValue(selection),
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          syncFacadeProvider.overrideWith((_) => _Sync()),
          callFacadeProvider.overrideWith((_) => _Calls(events)),
        ],
      );
      addTearDown(() {
        container.dispose();
        selection.dispose();
        consent.dispose();
        account.dispose();
      });
      final dispatch = container.read(nativeProductEventDispatcherProvider);
      await dispatch('onCall', {'id': 'ring', 'state': 'RINGING'});
      await dispatch('onCall', {'id': 'end', 'state': 'MISSED'});
      expect(events, ['call:ring', 'call:end']);
    },
  );

  test(
    'production call dispatcher requires opt-in and call consent for server',
    () async {
      final events = <String>[];
      final tokens = _AccountTokens();
      final account = _ScopedAccount(tokens);
      final store = SourceCallTransportStore(preferences: _Prefs());
      await store.write('account-a', 'source', 'server');
      final selection = SourceCallTransportService(
        SourceCallTransportFacade(account: account, store: store),
      );
      final consent = SourcePurposeConsentService(
        (_) async =>
            const PurposeScope('account-a', 'source', 'main', 'session'),
      )..foreground(true);
      final route = _CallServer();
      final container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          sourceCallTransportServiceProvider.overrideWithValue(selection),
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          sourceCallServerRouteServiceProvider.overrideWith((_) async => route),
          syncFacadeProvider.overrideWith((_) => _Sync()),
          callFacadeProvider.overrideWith((_) => _Calls(events)),
        ],
      );
      addTearDown(() async {
        container.dispose();
        selection.dispose();
        consent.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      final dispatch = container.read(nativeProductEventDispatcherProvider);
      const a = '11111111-1111-4111-8111-111111111111';
      const b = '22222222-2222-4222-8222-222222222222';
      await dispatch('onCall', {'state': 'RINGING', 'callGeneration': a});
      expect(route.sends, 0);
      await consent.grant(SourcePurpose.callObservation);
      await dispatch('onCall', {'state': 'MISSED', 'callGeneration': a});
      await dispatch('onCall', {'state': 'RINGING', 'callGeneration': b});
      expect(route.sends, 1);
      await dispatch('onCall', {'id': 'tokenless', 'state': 'MISSED'});
      expect(events, isEmpty);
      consent.withdraw(SourcePurpose.callObservation);
      await dispatch('onCall', {
        'id': 'late',
        'state': 'MISSED',
        'callGeneration': b,
      });
      expect(events, isEmpty);
    },
  );

  test(
    'production dispatcher routes product events and fences stale consent',
    () async {
      final events = <String>[];
      final notifications = _Notifications(events);
      final coordinator = _Coordinator();
      final container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          sourceSmsTransportServiceProvider.overrideWithValue(_Selection()),
          sourceCallTransportServiceProvider.overrideWithValue(
            _CallSelection(),
          ),
          syncFacadeProvider.overrideWith((_) => _Sync()),
          callFacadeProvider.overrideWith((_) => _Calls(events)),
          smsFacadeProvider.overrideWith((_) => _Sms(events)),
          notificationFacadeProvider.overrideWith((_) => notifications),
          notificationRelayCoordinatorProvider.overrideWith(
            (_) async => coordinator,
          ),
        ],
      );
      addTearDown(container.dispose);
      final dispatch = container.read(nativeProductEventDispatcherProvider);
      await dispatch('onCall', {'id': '1'});
      await dispatch('onSms', {'id': '2'});
      await dispatch('onNotification', {
        'id': '3',
        'packageName': 'example.app',
      });
      expect(events, ['call:1', 'sms:2', 'notification:3']);
      final consent = container.read(foregroundNotificationConsentProvider);
      void start() => consent.start(
        packageName: 'example.app',
        userId: 'u',
        deviceId: 's',
        peerId: 'm',
        sessionCurrent: () async => true,
      );
      start();
      notifications.gate = Completer<void>();
      notifications.entered = Completer<void>();
      final pending = dispatch('onNotification', {
        'id': '4',
        'packageName': 'example.app',
      });
      await notifications.entered!.future;
      consent.stop();
      start();
      notifications.gate!.complete();
      await pending;
      expect(coordinator.calls, 0);
      expect(consent.failed, isFalse);
    },
  );
  test(
    'account switch from legacy choice requires explicit new choice',
    () async {
      final events = <String>[];
      final tokens = _AccountTokens();
      final account = _ScopedAccount(tokens);
      final selection = SourceSmsTransportService(
        SourceSmsTransportFacade(
          account: account,
          store: SourceSmsTransportStore(preferences: _Prefs()),
        ),
      );
      final route = _ServerRoute();
      final container = ProviderContainer(
        overrides: [
          sourceSmsTransportServiceProvider.overrideWithValue(selection),
          sourceSmsNativeRouteServiceProvider.overrideWith(
            (ref) async => route,
          ),
          syncFacadeProvider.overrideWith((ref) => _Sync()),
          smsFacadeProvider.overrideWith((ref) => _Sms(events)),
        ],
      );
      addTearDown(() async {
        container.dispose();
        selection.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      await selection.select(SourceSmsTransport.legacy);
      final dispatch = container
          .read(nativeProductEventServiceProvider)
          .dispatch;
      await dispatch('onSms', {'id': 'a'});
      expect(events, ['sms:a']);
      tokens.value = _AccountTokens.token('account-b');
      account.changes.add(null);
      await dispatch('onSms', {'id': 'b'});
      expect(events, ['sms:a']);
      expect(route.sends, 0);
      await selection.select(SourceSmsTransport.legacy);
      await dispatch('onSms', {'id': 'b-explicit'});
      expect(events, ['sms:a', 'sms:b-explicit']);
    },
  );

  test(
    'SMS selection fails closed and server requires foreground grant',
    () async {
      final events = <String>[];
      final choice = _Selection();
      final route = _ServerRoute();
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('u', 's', 'm', 'session'),
      );
      addTearDown(consent.dispose);
      final container = ProviderContainer(
        overrides: [
          sourceSmsTransportServiceProvider.overrideWithValue(choice),
          sourceSmsNativeRouteServiceProvider.overrideWith((_) async => route),
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          foregroundSmsIngressServiceProvider.overrideWithValue(
            _Ingress(consent),
          ),
          syncFacadeProvider.overrideWith((_) => _Sync()),
          smsFacadeProvider.overrideWith((_) => _Sms(events)),
        ],
      );
      addTearDown(container.dispose);
      final dispatch = container
          .read(nativeProductEventServiceProvider)
          .dispatch;
      choice.fail = true;
      await dispatch('onSms', {'id': 'blocked'});
      expect(events, isEmpty);
      choice.fail = false;
      choice.value = null;
      await dispatch('onSms', {'id': 'unselected'});
      expect(events, isEmpty);
      expect(route.sends, 0);
      choice.value = SourceSmsTransport.legacy;
      choice.pending = Completer<SourceSmsTransport?>();
      final staleDispatch = dispatch('onSms', {'id': 'selection-race'});
      await Future<void>.delayed(Duration.zero);
      choice.revision++;
      choice.value = SourceSmsTransport.server;
      choice.pending!.complete(SourceSmsTransport.legacy);
      await staleDispatch;
      choice.pending = null;
      expect(events, isEmpty);
      expect(route.sends, 0);
      choice.value = SourceSmsTransport.server;
      await dispatch('onSms', {'id': 'no-grant'});
      expect(events, isEmpty);
      consent.foreground(true);
      expect(await consent.grant(SourcePurpose.smsObservation), isTrue);
      await dispatch('onSms', {'id': 'stale', 'ingressEpoch': 'old'});
      expect(route.sends, 0);
      await dispatch('onSms', {'id': 'allowed', 'ingressEpoch': 'active'});
      expect(route.sends, 1);
      consent.foreground(false);
      await dispatch('onSms', {'id': 'background', 'ingressEpoch': 'active'});
      expect(events, isEmpty);
      expect(route.sends, 1);
    },
  );
  for (final throws in [false, true]) {
    test(
      'unavailable route reports only current pre-record loss (throws: $throws)',
      () async {
        final events = <String>[];
        final choice = _Selection()..value = SourceSmsTransport.server;
        final consent = SourcePurposeConsentService(
          (_) async => const PurposeScope('u', 's', 'm', 'session'),
        );
        consent.foreground(true);
        expect(await consent.grant(SourcePurpose.smsObservation), isTrue);
        final ingress = _Ingress(consent);
        final pending = Completer<SourceSmsNativeRouteService?>();
        final container = ProviderContainer(
          overrides: [
            sourceSmsTransportServiceProvider.overrideWithValue(choice),
            foregroundSmsIngressServiceProvider.overrideWithValue(ingress),
            sourceSmsNativeRouteServiceProvider.overrideWith(
              (_) => pending.future,
            ),
            syncFacadeProvider.overrideWith((_) => _Sync()),
            smsFacadeProvider.overrideWith((_) => _Sms(events)),
          ],
        );
        addTearDown(() {
          container.dispose();
          consent.dispose();
        });
        final dispatch = container
            .read(nativeProductEventServiceProvider)
            .dispatch;
        await dispatch('onSms', {'ingressEpoch': 'stale'});
        expect(ingress.warnings, 0);
        final work = dispatch('onSms', {
          'ingressEpoch': 'active',
          'body': 'private',
        });
        await Future<void>.delayed(Duration.zero);
        if (throws) {
          pending.completeError(StateError('unavailable'));
        } else {
          pending.complete(null);
        }
        await work;
        expect(ingress.warnings, 1);
        expect(events, isEmpty);
        choice.revision++;
        consent.foreground(false);
        await dispatch('onSms', {'ingressEpoch': 'active'});
        expect(ingress.warnings, 1);
      },
    );
  }
  test('late unavailable route cannot report to a changed owner', () async {
    final events = <String>[];
    final choice = _Selection()..value = SourceSmsTransport.server;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'session'),
    );
    consent.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    final ingress = _Ingress(consent);
    final pending = Completer<SourceSmsNativeRouteService?>();
    final container = ProviderContainer(
      overrides: [
        sourceSmsTransportServiceProvider.overrideWithValue(choice),
        foregroundSmsIngressServiceProvider.overrideWithValue(ingress),
        sourceSmsNativeRouteServiceProvider.overrideWith((_) => pending.future),
        syncFacadeProvider.overrideWith((_) => _Sync()),
        smsFacadeProvider.overrideWith((_) => _Sms(events)),
      ],
    );
    addTearDown(() {
      container.dispose();
      consent.dispose();
    });
    final work = container.read(nativeProductEventServiceProvider).dispatch(
      'onSms',
      {'ingressEpoch': 'active', 'body': 'private'},
    );
    await Future<void>.delayed(Duration.zero);
    choice.revision++;
    pending.complete(null);
    await work;
    expect(ingress.warnings, 0);
    expect(events, isEmpty);
  });
  for (final throws in [false, true]) {
    test(
      'late route resolution after real lease replacement is silent (throws: $throws)',
      () async {
        final events = <String>[];
        final choice = _Selection()..value = SourceSmsTransport.server;
        final consent = SourcePurposeConsentService(
          (_) async => const PurposeScope('u', 's', 'm', 'session'),
        );
        final native = _IngressNative();
        final ingress = ForegroundSmsIngressService(native, consent, choice);
        final pending = Completer<SourceSmsNativeRouteService?>();
        final container = ProviderContainer(
          overrides: [
            sourceSmsTransportServiceProvider.overrideWithValue(choice),
            foregroundSmsIngressServiceProvider.overrideWithValue(ingress),
            sourceSmsNativeRouteServiceProvider.overrideWith(
              (_) => pending.future,
            ),
            syncFacadeProvider.overrideWith((_) => _Sync()),
            smsFacadeProvider.overrideWith((_) => _Sms(events)),
          ],
        );
        addTearDown(() async {
          container.dispose();
          ingress.dispose();
          consent.dispose();
          await choice.changes.close();
          await choice.sessions.close();
        });
        consent.foreground(true);
        ingress.foreground(true);
        await consent.grant(SourcePurpose.smsObservation);
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        final oldEpoch = native.starts.single;
        final work = container.read(nativeProductEventServiceProvider).dispatch(
          'onSms',
          {'ingressEpoch': oldEpoch},
        );
        await Future<void>.delayed(Duration.zero);
        consent.withdraw(SourcePurpose.smsObservation);
        await consent.grant(SourcePurpose.smsObservation);
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(native.starts.last, isNot(oldEpoch));
        if (throws) {
          pending.completeError(StateError('unavailable'));
        } else {
          pending.complete(null);
        }
        await work;
        expect(ingress.preRecordUnavailable, isFalse);
        expect(events, isEmpty);
      },
    );
  }
  test('route send failure is not classified as pre-record loss', () async {
    final events = <String>[];
    final choice = _Selection()..value = SourceSmsTransport.server;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'session'),
    );
    consent.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    final ingress = _Ingress(consent);
    final route = _ServerRoute()..fail = true;
    final container = ProviderContainer(
      overrides: [
        sourceSmsTransportServiceProvider.overrideWithValue(choice),
        foregroundSmsIngressServiceProvider.overrideWithValue(ingress),
        sourceSmsNativeRouteServiceProvider.overrideWith((_) async => route),
        syncFacadeProvider.overrideWith((_) => _Sync()),
        smsFacadeProvider.overrideWith((_) => _Sms(events)),
      ],
    );
    addTearDown(() {
      container.dispose();
      consent.dispose();
    });
    await expectLater(
      container.read(nativeProductEventServiceProvider).dispatch('onSms', {
        'ingressEpoch': 'active',
      }),
      throwsStateError,
    );
    expect(route.sends, 1);
    expect(ingress.warnings, 0);
    expect(ingress.outcomes, 1);
    expect(events, isEmpty);
  });
  test('successful send preserves real prior unconfirmed outcome', () async {
    final events = <String>[];
    final choice = _Selection()..value = SourceSmsTransport.server;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'session'),
    );
    final native = _IngressNative();
    final ingress = ForegroundSmsIngressService(native, consent, choice);
    final route = _ServerRoute()..fail = true;
    final container = ProviderContainer(
      overrides: [
        sourceSmsTransportServiceProvider.overrideWithValue(choice),
        foregroundSmsIngressServiceProvider.overrideWithValue(ingress),
        sourceSmsNativeRouteServiceProvider.overrideWith((_) async => route),
        syncFacadeProvider.overrideWith((_) => _Sync()),
        smsFacadeProvider.overrideWith((_) => _Sms(events)),
      ],
    );
    addTearDown(() async {
      container.dispose();
      ingress.dispose();
      consent.dispose();
      await choice.changes.close();
      await choice.sessions.close();
    });
    consent.foreground(true);
    ingress.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final epoch = native.starts.last;
    final dispatch = container.read(nativeProductEventServiceProvider).dispatch;
    await expectLater(
      dispatch('onSms', {'ingressEpoch': epoch}),
      throwsStateError,
    );
    expect(ingress.outcomeUnconfirmed, isTrue);
    route.fail = false;
    await dispatch('onSms', {'ingressEpoch': epoch});
    expect(ingress.outcomeUnconfirmed, isTrue);
    expect(ingress.preRecordUnavailable, isFalse);
    expect(events, isEmpty);
  });
  test('late send failure cannot warn a replaced foreground lease', () async {
    final events = <String>[];
    final choice = _Selection()..value = SourceSmsTransport.server;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'session'),
    );
    final native = _IngressNative();
    final ingress = ForegroundSmsIngressService(native, consent, choice);
    final route = _ServerRoute()
      ..fail = true
      ..gate = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        sourceSmsTransportServiceProvider.overrideWithValue(choice),
        foregroundSmsIngressServiceProvider.overrideWithValue(ingress),
        sourceSmsNativeRouteServiceProvider.overrideWith((_) async => route),
        syncFacadeProvider.overrideWith((_) => _Sync()),
        smsFacadeProvider.overrideWith((_) => _Sms(events)),
      ],
    );
    addTearDown(() async {
      container.dispose();
      ingress.dispose();
      consent.dispose();
      await choice.changes.close();
      await choice.sessions.close();
    });
    consent.foreground(true);
    ingress.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final oldEpoch = native.starts.last;
    final work = container.read(nativeProductEventServiceProvider).dispatch(
      'onSms',
      {'ingressEpoch': oldEpoch},
    );
    final assertion = expectLater(work, throwsStateError);
    for (var i = 0; i < 10 && route.sends == 0; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(route.sends, 1);
    consent.withdraw(SourcePurpose.smsObservation);
    await consent.grant(SourcePurpose.smsObservation);
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(native.starts.last, isNot(oldEpoch));
    route.gate!.complete();
    await assertion;
    expect(ingress.outcomeUnconfirmed, isFalse);
    expect(events, isEmpty);
  });
}
