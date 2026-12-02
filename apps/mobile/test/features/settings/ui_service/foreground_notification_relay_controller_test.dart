import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_relay_controller.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';

class _Coordinator implements NotificationRelayCoordinator {
  final pending = Completer<NotificationRelayScope?>();
  int discards = 0;
  int failures = 0;
  int sends = 0;
  bool sendFails = false;
  Completer<int>? pendingSend;
  @override
  Future<int> flushHeld() async {
    if (sendFails) throw StateError('offline');
    return pendingSend?.future ?? sends;
  }

  @override
  Future<NotificationRelayScope?> scopeFor(String packageName) =>
      pending.future;
  @override
  Future<void> discardHeld() async {
    discards++;
    if (failures > 0) {
      failures--;
      throw StateError('cleanup failed');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'stop during preflight prevents activation and discards held ciphertext',
    () async {
      final coordinator = _Coordinator();
      final container = ProviderContainer(
        overrides: [
          selectedPackagesProvider.overrideWith((ref) => {'app'}),
          notificationRelayCoordinatorProvider.overrideWith(
            (ref) async => coordinator,
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        foregroundNotificationRelayControllerProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      final controller = container.read(
        foregroundNotificationRelayControllerProvider,
      );
      final result = controller.start('app');
      await Future<void>.delayed(Duration.zero);
      controller.stop();
      coordinator.pending.complete(
        NotificationRelayScope(
          userId: 'user',
          deviceId: 'source',
          peerId: 'main',
          sessionCurrent: () async => true,
        ),
      );
      expect(await result, isFalse);
      expect(
        container.read(foregroundNotificationConsentProvider).active,
        isFalse,
      );
      await Future<void>.delayed(Duration.zero);
      expect(coordinator.discards, greaterThan(0));
    },
  );
  test(
    'failed discard can be retried and Start remains fail closed until cleanup',
    () async {
      final coordinator = _Coordinator()..failures = 1;
      final container = ProviderContainer(
        overrides: [
          selectedPackagesProvider.overrideWith((ref) => {'app'}),
          notificationRelayCoordinatorProvider.overrideWith(
            (ref) async => coordinator,
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        foregroundNotificationRelayControllerProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      final controller = container.read(
        foregroundNotificationRelayControllerProvider,
      );
      final first = controller.start('app');
      await Future<void>.delayed(Duration.zero);
      coordinator.pending.complete(
        NotificationRelayScope(
          userId: 'user',
          deviceId: 'source',
          peerId: 'main',
          sessionCurrent: () async => true,
        ),
      );
      expect(await first, isTrue);
      controller.stop();
      expect(await controller.start('app'), isFalse);
      expect(controller.active, isFalse);
      controller.stop();
      expect(await controller.start('app'), isTrue);
      expect(coordinator.discards, greaterThanOrEqualTo(2));
    },
  );
  test(
    'retry preserves failure without queued work, clears only after send, and fences stop',
    () async {
      final coordinator = _Coordinator();
      final container = ProviderContainer(
        overrides: [
          selectedPackagesProvider.overrideWith((ref) => {'app'}),
          notificationRelayCoordinatorProvider.overrideWith(
            (ref) async => coordinator,
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        foregroundNotificationRelayControllerProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      final controller = container.read(
        foregroundNotificationRelayControllerProvider,
      );
      final first = controller.start('app');
      await Future<void>.delayed(Duration.zero);
      coordinator.pending.complete(
        NotificationRelayScope(
          userId: 'user',
          deviceId: 'source',
          peerId: 'main',
          sessionCurrent: () async => true,
        ),
      );
      expect(await first, isTrue);
      final consent = container.read(foregroundNotificationConsentProvider);
      consent.reportFailure();
      await controller.retry();
      expect(controller.failed, isTrue);
      expect(controller.busy, isFalse);
      coordinator.sendFails = true;
      await controller.retry();
      expect(controller.failed, isTrue);
      coordinator.sendFails = false;
      coordinator.sends = 1;
      await controller.retry();
      expect(controller.failed, isFalse);
      consent.reportFailure();
      coordinator.pendingSend = Completer<int>();
      final pending = controller.retry();
      await Future<void>.delayed(Duration.zero);
      expect(controller.busy, isTrue);
      controller.stop();
      coordinator.pendingSend!.complete(1);
      await pending;
      expect(controller.active, isFalse);
      expect(controller.busy, isFalse);
    },
  );
}
