import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/notifications/ui_service/foreground_notification_check_controller.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';

class _Coordinator implements NotificationRelayCoordinator {
  int calls = 0;
  bool fail = false;
  Completer<NotificationPullResult>? pending;
  Future<bool> Function()? guard;
  @override
  Future<NotificationPullResult> receive({
    required Future<bool> Function() foregroundCurrent,
  }) async {
    calls++;
    guard = foregroundCurrent;
    if (fail) throw StateError('unavailable');
    return pending?.future ??
        const NotificationPullResult(received: 2, hasMore: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications extends NotificationFacade {
  _Notifications(Ref ref)
    : super(
        ref: ref,
        logger: Logger(),
        sendOrQueue: (_, _) async => true,
        notify:
            ({
              required int id,
              required String title,
              required String body,
              NotificationPayload? payload,
            }) async {},
      );
  int loads = 0;
  bool failLoad = false;
  Completer<void>? pendingLoad;
  @override
  Future<void> load() async {
    loads++;
    if (failLoad) throw StateError('load failed');
    await pendingLoad?.future;
  }
}

void main() {
  late _Coordinator coordinator;
  late _Notifications notifications;
  late ProviderContainer container;
  late ProviderSubscription<ForegroundNotificationCheckController> subscription;
  setUp(() {
    coordinator = _Coordinator();
    container = ProviderContainer(
      overrides: [
        notificationRelayCoordinatorProvider.overrideWith(
          (ref) async => coordinator,
        ),
        notificationFacadeProvider.overrideWith(
          (ref) => notifications = _Notifications(ref),
        ),
      ],
    );
    subscription = container.listen(
      foregroundNotificationCheckControllerProvider,
      (_, _) {},
    );
  });
  tearDown(() {
    subscription.close();
    container.dispose();
  });

  test(
    'success refreshes stored notifications and exposes only persisted count and partial flag',
    () async {
      final controller = container.read(
        foregroundNotificationCheckControllerProvider,
      );
      expect(controller.received, isNull);
      await controller.check();
      expect(coordinator.calls, 1);
      expect(notifications.loads, greaterThanOrEqualTo(1));
      expect(controller.received, 2);
      expect(controller.hasMore, isTrue);
      expect(controller.busy, isFalse);
      expect(controller.failed, isFalse);
    },
  );

  test(
    'coordinator or local refresh failure reports failure, retry clears it',
    () async {
      final controller = container.read(
        foregroundNotificationCheckControllerProvider,
      );
      coordinator.fail = true;
      await controller.check();
      expect(controller.failed, isTrue);
      expect(controller.received, isNull);
      coordinator.fail = false;
      await controller.check();
      notifications.failLoad = true;
      await controller.check();
      expect(controller.failed, isTrue);
      expect(controller.received, isNull);
      notifications.failLoad = false;
      await controller.check();
      expect(controller.failed, isFalse);
      expect(controller.received, 2);
    },
  );

  test('failed pull still reloads locally committed notifications', () async {
    final controller = container.read(
      foregroundNotificationCheckControllerProvider,
    );
    container.read(notificationFacadeProvider.notifier);
    final before = notifications.loads;
    coordinator.fail = true;
    await controller.check();
    expect(notifications.loads, before + 1);
    expect(controller.failed, isTrue);
    expect(controller.received, isNull);
    expect(controller.busy, isFalse);
  });

  test('leaving during failure refresh suppresses stale error', () async {
    final controller = container.read(
      foregroundNotificationCheckControllerProvider,
    );
    container.read(notificationFacadeProvider.notifier);
    notifications.pendingLoad = Completer<void>();
    coordinator.fail = true;
    final pending = controller.check();
    await Future<void>.delayed(Duration.zero);
    expect(controller.busy, isTrue);
    controller.setForeground(false, notify: false);
    notifications.pendingLoad!.complete();
    await pending;
    expect(controller.failed, isFalse);
    expect(controller.received, isNull);
  });

  test(
    'background revokes in-flight guard, suppresses stale result and duplicate check',
    () async {
      coordinator.pending = Completer<NotificationPullResult>();
      final controller = container.read(
        foregroundNotificationCheckControllerProvider,
      );
      final pending = controller.check();
      await Future<void>.delayed(Duration.zero);
      expect(controller.busy, isTrue);
      await controller.check();
      expect(coordinator.calls, 1);
      expect(await coordinator.guard!(), isTrue);
      controller.setForeground(false);
      expect(await coordinator.guard!(), isFalse);
      expect(controller.busy, isFalse);
      await controller.check();
      expect(coordinator.calls, 1);
      coordinator.pending!.complete(
        const NotificationPullResult(received: 5, hasMore: false),
      );
      await pending;
      expect(controller.received, isNull);
      expect(controller.failed, isFalse);
      controller.setForeground(true);
      coordinator.pending = null;
      await controller.check();
      expect(controller.received, 2);
    },
  );

  test('leaving during local refresh does not expose stale count', () async {
    final controller = container.read(
      foregroundNotificationCheckControllerProvider,
    );
    // Initialize the facade, then delay only the refresh performed by check.
    container.read(notificationFacadeProvider.notifier);
    notifications.pendingLoad = Completer<void>();
    final pending = controller.check();
    await Future<void>.delayed(Duration.zero);
    expect(controller.busy, isTrue);
    controller.setForeground(false, notify: false);
    notifications.pendingLoad!.complete();
    await pending;
    expect(controller.received, isNull);
    expect(controller.failed, isFalse);
  });
}
