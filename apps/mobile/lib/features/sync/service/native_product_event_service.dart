import 'package:mirrorline/features/sync/service/foreground_sms_ingress_service.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/features/sync/service/foreground_notification_consent_service.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_native_route_service.dart';

final nativeProductEventServiceProvider = Provider<NativeProductEventService>(
  NativeProductEventService.new,
);

class NativeProductEventService {
  NativeProductEventService(this._ref);
  final Ref _ref;
  Future<void> dispatch(String type, Map<dynamic, dynamic> data) async {
    if (type == 'onSms') {
      await _dispatchSms(data);
      return;
    }
    final consent = _ref.read(foregroundNotificationConsentProvider);
    final foregroundRelay =
        type == 'onNotification' &&
        consent.active &&
        consent.selectedPackage == data['packageName'];
    final relayGeneration = foregroundRelay ? consent.generation : null;
    if (!_ref.read(syncFacadeProvider.notifier).isSource && !foregroundRelay) {
      return;
    }
    final now = DateTime.now();
    final id = const Uuid().v4();

    if (type == 'onCall') {
      await _ref
          .read(callFacadeProvider.notifier)
          .handleNativeEvent(data, id: id, now: now);
    } else if (type == 'onNotification') {
      final selected = foregroundRelay;
      NotificationRelayCoordinator? relayCoordinator;
      try {
        await _ref
            .read(notificationFacadeProvider.notifier)
            .handleNativeEvent(
              data,
              id: id,
              now: now,
              encryptedRelay: selected
                  ? (event) async {
                      if (consent.generation != relayGeneration) {
                        throw StateError('Notification relay unavailable');
                      }
                      final coordinator = await _ref.read(
                        notificationRelayCoordinatorProvider.future,
                      );
                      relayCoordinator = coordinator;
                      if (coordinator == null ||
                          consent.generation != relayGeneration) {
                        throw StateError('Notification relay unavailable');
                      }
                      await coordinator.sendCaptured(
                        event,
                        expectedGeneration: relayGeneration!,
                      );
                    }
                  : null,
            );
        if (selected &&
            consent.generation == relayGeneration &&
            (consent.hasHeld || consent.inspectionFailed) &&
            relayCoordinator != null) {
          try {
            final held = await relayCoordinator!.hasRetryableHeld();
            if (consent.generation == relayGeneration) consent.setHeld(held);
          } catch (_) {
            if (consent.generation == relayGeneration) {
              consent.reportInspectionFailure();
            }
          }
        }
      } catch (error) {
        if (selected && consent.generation == relayGeneration) {
          if (error is NotificationRelayFailure &&
              error.kind == NotificationRelayFailureKind.held &&
              relayCoordinator != null) {
            try {
              final held = await relayCoordinator!.hasRetryableHeld();
              if (consent.generation == relayGeneration) {
                consent.setHeld(held);
              }
            } catch (_) {
              // A failed read cannot establish that retry is available.
              if (consent.generation == relayGeneration) {
                consent.reportInspectionFailure();
              }
            }
          } else {
            consent.reportNotQueued();
          }
        }
        // The prototype never falls back to legacy after selecting relay.
      }
    } else if (type == 'onNotificationRemoved') {
      await _ref
          .read(notificationFacadeProvider.notifier)
          .handleNativeRemoval(data);
    }
  }

  Future<void> _dispatchSms(Map<dynamic, dynamic> data) async {
    final selection = _ref.read(sourceSmsTransportServiceProvider);
    final generation = selection.generation;
    SourceSmsTransport? transport;
    try {
      transport = await selection.read();
    } catch (_) {
      // An unreadable selection cannot authorize a legacy send.
      return;
    }
    if (transport == null || !selection.current(generation)) return;
    final id = const Uuid().v4();
    final now = DateTime.now();
    final sms = _ref.read(smsFacadeProvider.notifier);
    if (transport == SourceSmsTransport.legacy) {
      if (data.containsKey('ingressEpoch') || !selection.current(generation)) {
        return;
      }
      if (_ref.read(syncFacadeProvider.notifier).isSource) {
        await sms.handleNativeEvent(
          data,
          id: id,
          now: now,
          beforeSend: () => selection.current(generation),
        );
      }
      return;
    }
    final epoch = data['ingressEpoch'];
    final ingress = _ref.read(foregroundSmsIngressServiceProvider);
    final lease = ingress.leaseForEvent(epoch);
    if (lease == null || epoch is! String) return;
    bool current() =>
        selection.current(generation) && ingress.eventCurrent(epoch, lease);
    SourceSmsNativeRouteService? route;
    try {
      route = await _ref.read(sourceSmsNativeRouteServiceProvider.future);
    } catch (_) {
      // A missing relay is not permission to fall back to LAN.
    }
    if (route == null) {
      if (current()) ingress.reportPreRecordUnavailable(epoch, lease);
      return;
    }
    if (!current()) return;
    try {
      await route.send(data, id: id, now: now, lease: lease, current: current);
    } catch (_) {
      if (current()) ingress.reportOutcomeUnconfirmed(epoch, lease);
      rethrow;
    }
  }
}
