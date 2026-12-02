import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/settings/service/foreground_relay_service.dart';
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

class _FailedSelection implements SelectedPackagesActionsService {
  @override
  Future<void> load() async => throw StateError('load failed');

  @override
  Future<bool> setSelected(String packageName, bool selected) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'selection load and save failures pass through the service boundary',
    () async {
      final container = ProviderContainer(
        overrides: [
          selectedPackagesActionsServiceProvider.overrideWithValue(
            _FailedSelection(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(selectedPackagesReadyProvider.future),
        throwsStateError,
      );
      expect(
        await container
            .read(settingsControllerProvider)
            .setPackageSelected('app', true),
        isFalse,
      );
    },
  );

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
    await first.read(selectedPackagesReadyProvider.future);
    final settings = first.read(settingsControllerProvider);
    final results = await Future.wait([
      settings.setPackageSelected('app.one', true),
      settings.setPackageSelected('app.two', true),
    ]);
    expect(results, [true, true]);
    expect(first.read(foregroundNotificationConsentProvider).active, isFalse);
    expect(coordinator.scopeReads, 0);
    first.dispose();

    final second = createContainer();
    addTearDown(second.dispose);
    await second.read(selectedPackagesReadyProvider.future);
    expect(second.read(selectedPackagesProvider), {'app.one', 'app.two'});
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
