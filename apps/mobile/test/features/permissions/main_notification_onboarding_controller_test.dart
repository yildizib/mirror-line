import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/permissions/ui_service/main_notification_onboarding_controller.dart';

class _Gateway implements PermissionStatusGateway {
  final reads = <PermissionKind>[];
  PermissionState current = PermissionState.denied;
  int requests = 0;
  int settingsCalls = 0;
  bool settingsResult = true;
  bool failRequest = false;
  Completer<void>? requestWait;
  Completer<PermissionState>? readWait;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    reads.add(kind);
    final wait = readWait;
    readWait = null;
    return wait == null ? current : wait.future;
  }

  @override
  Future<void> requestSourceNotifications() async {}

  @override
  Future<void> requestContacts() async {}

  @override
  Future<void> requestCalls() async {}

  @override
  Future<void> requestSms() async {}

  @override
  Future<void> requestNotifications() async {
    requests++;
    if (failRequest) throw StateError('request failed');
    await requestWait?.future;
  }

  @override
  Future<bool> openSettings() async {
    settingsCalls++;
    return settingsResult;
  }

  @override
  Future<bool> openNotificationAccessSettings() async => false;
}

void main() {
  test(
    'reads only notification status and requests only on explicit action',
    () async {
      final gateway = _Gateway();
      final controller = MainNotificationOnboardingController(
        PermissionStatusFacade(gateway),
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.permission, PermissionState.denied);
      expect(controller.hasResult, isFalse);
      expect(gateway.requests, 0);
      gateway.current = PermissionState.granted;
      await controller.request();
      expect(controller.permission, PermissionState.granted);
      expect(controller.hasResult, isTrue);
      expect(gateway.requests, 1);
      expect(gateway.reads, everyElement(PermissionKind.notifications));
    },
  );

  test(
    'request failure rereads status and settings failure remains visible',
    () async {
      final gateway = _Gateway()
        ..failRequest = true
        ..settingsResult = false;
      final controller = MainNotificationOnboardingController(
        PermissionStatusFacade(gateway),
      );
      addTearDown(controller.dispose);
      await controller.request();
      expect(controller.permission, PermissionState.denied);
      await controller.openSettings();
      expect(controller.settingsFailed, isTrue);
      gateway.current = PermissionState.unavailable;
      await controller.refreshOnResume();
      expect(controller.permission, PermissionState.unavailable);
      expect(controller.settingsFailed, isTrue);
    },
  );

  test('duplicate requests are ignored and resume refresh is queued', () async {
    final gateway = _Gateway()..requestWait = Completer<void>();
    final controller = MainNotificationOnboardingController(
      PermissionStatusFacade(gateway),
    );
    addTearDown(controller.dispose);
    final first = controller.request();
    await controller.request();
    await controller.refreshOnResume();
    expect(gateway.requests, 1);
    gateway.current = PermissionState.permanentlyDenied;
    gateway.requestWait!.complete();
    await first;
    expect(controller.permission, PermissionState.permanentlyDenied);
    expect(gateway.reads.length, 2);
    expect(controller.busy, isFalse);
  });

  test('disposed controller discards an outstanding status response', () async {
    final gateway = _Gateway()..readWait = Completer<PermissionState>();
    final wait = gateway.readWait!;
    final controller = MainNotificationOnboardingController(
      PermissionStatusFacade(gateway),
    );
    var notifications = 0;
    controller.addListener(() => notifications++);
    final pending = controller.load();
    controller.dispose();
    wait.complete(PermissionState.granted);
    await pending;
    expect(controller.permission, isNull);
    expect(notifications, 1);
  });
}
