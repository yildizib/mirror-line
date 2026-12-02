import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';

void main() {
  test(
    'consent defaults off and matches exactly one session, device, peer and app',
    () async {
      final controller = ForegroundNotificationConsentController();
      addTearDown(controller.dispose);
      Future<bool> check({
        String app = 'app',
        String user = 'user',
        String device = 'source',
        String peer = 'main',
      }) => controller.consentCurrent(
        packageName: app,
        userId: user,
        deviceId: device,
        peerId: peer,
      );
      expect(await check(), isFalse);
      controller.start(
        packageName: 'app',
        userId: 'user',
        deviceId: 'source',
        peerId: 'main',
        sessionCurrent: () async => true,
      );
      expect(await check(), isTrue);
      expect(await check(app: 'other'), isFalse);
      expect(await check(user: 'other'), isFalse);
      expect(await check(device: 'other'), isFalse);
      expect(await check(peer: 'other'), isFalse);
      controller.stop();
      expect(await check(), isFalse);
    },
  );

  test('stop and account change invalidate in-flight guard', () async {
    final controller = ForegroundNotificationConsentController();
    addTearDown(controller.dispose);
    final pending = Completer<bool>();
    controller.start(
      packageName: 'app',
      userId: 'user',
      deviceId: 'source',
      peerId: 'main',
      sessionCurrent: () => pending.future,
    );
    final check = controller.consentCurrent(
      packageName: 'app',
      userId: 'user',
      deviceId: 'source',
      peerId: 'main',
    );
    controller.stop();
    pending.complete(true);
    expect(await check, isFalse);
    controller.start(
      packageName: 'app',
      userId: 'user',
      deviceId: 'source',
      peerId: 'main',
      sessionCurrent: () async => false,
    );
    expect(
      await controller.consentCurrent(
        packageName: 'app',
        userId: 'user',
        deviceId: 'source',
        peerId: 'main',
      ),
      isFalse,
    );
  });
}
