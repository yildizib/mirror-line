import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/features/sync/service/foreground_notification_consent_service.dart';

final notificationRelayCoordinatorProvider =
    FutureProvider<NotificationRelayCoordinator?>((ref) async {
      final account = ref.watch(accountSessionFacadeProvider);
      final keys = await ref.watch(keyLifecycleFacadeProvider.future);
      final relay = await ref.watch(encryptedRelayFacadeProvider.future);
      final tokens = await account.tokenStore.read();
      if (keys == null ||
          relay == null ||
          tokens == null ||
          keys.userId != tokens.userId ||
          keys.deviceId != tokens.deviceId) {
        return null;
      }
      final coordinator = NotificationRelayCoordinator(
        account: account,
        keys: keys,
        relay: relay,
        dao: ref.read(encryptedRelayDaoProvider),
        consent: ref.read(foregroundNotificationConsentProvider),
        tokens: tokens,
        watched: (package) =>
            ref.read(watchedAppsProvider.notifier).isWatched(package),
      );
      await coordinator.discardHeld();
      ref.onDispose(coordinator.dispose);
      return coordinator;
    });
