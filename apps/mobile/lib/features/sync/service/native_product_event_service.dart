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

final nativeProductEventServiceProvider = Provider<NativeProductEventService>(
  NativeProductEventService.new,
);

class NativeProductEventService {
  NativeProductEventService(this._ref);
  final Ref _ref;
  Future<void> dispatch(String type, Map<dynamic, dynamic> data) async {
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
    } else if (type == 'onSms') {
      await _ref
          .read(smsFacadeProvider.notifier)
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
}
