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
import 'package:mirrorline/features/sync/facade/verified_product_event.dart';
import 'package:mirrorline/features/sync/service/verified_product_event_service.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/features/sync/service/foreground_notification_consent_service.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync() : super(false);
  @override
  bool get isSource => true;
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
  }) async => events.add('call:${data['id']}');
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
  }) async => events.add('sms:${data['id']}');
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
}
