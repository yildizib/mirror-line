import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_relay_controller.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Coordinator implements NotificationRelayCoordinator {
  int scopeReads = 0;
  @override
  Future<NotificationRelayScope?> scopeFor(String packageName) async {
    scopeReads++;
    return NotificationRelayScope(
      userId: 'user',
      deviceId: 'source',
      peerId: 'main',
      sessionCurrent: () async => true,
    );
  }

  @override
  Future<void> discardHeld() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('persisted selection never grants foreground relay consent', () async {
    SharedPreferences.setMockInitialValues({
      'watched_packages': <String>[],
      'watched_packages_migrated': true,
    });
    final coordinator = _Coordinator();
    ProviderContainer createContainer() => ProviderContainer(
      overrides: [
        notificationRelayCoordinatorProvider.overrideWith(
          (ref) async => coordinator,
        ),
      ],
    );

    final first = createContainer();
    await first.read(watchedAppsProvider.notifier).load();
    expect(
      await first
          .read(watchedAppsProvider.notifier)
          .setWatched('app.one', true),
      isTrue,
    );
    expect(
      await first
          .read(watchedAppsProvider.notifier)
          .setWatched('app.two', true),
      isTrue,
    );
    expect(first.read(foregroundNotificationConsentProvider).active, isFalse);
    expect(coordinator.scopeReads, 0);
    first.dispose();

    final second = createContainer();
    addTearDown(second.dispose);
    await second.read(watchedAppsProvider.notifier).load();
    expect(second.read(watchedAppsProvider), {'app.one', 'app.two'});
    final consent = second.read(foregroundNotificationConsentProvider);
    expect(consent.active, isFalse);
    expect(coordinator.scopeReads, 0);
    final subscription = second.listen(
      foregroundNotificationRelayControllerProvider,
      (_, _) {},
    );
    final relay = subscription.read();
    expect(await relay.start('not.selected'), isFalse);
    expect(coordinator.scopeReads, 0);
    expect(await relay.start('app.one'), isTrue);
    expect(consent.selectedPackage, 'app.one');
    expect(coordinator.scopeReads, 1);
    relay.stop();
    expect(consent.active, isFalse);
    expect(await relay.start('app.two'), isTrue);
    expect(consent.selectedPackage, 'app.two');
    subscription.close();
    await Future<void>.delayed(Duration.zero);
    expect(consent.active, isFalse);
  });
}
