import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/base/io_account_http_transport.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_gateway.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';

final mainForegroundTransportFactoryProvider =
    Provider<
      ({AccountHttpTransport transport, void Function() close}) Function()
    >((ref) {
      return () {
        final transport = IoAccountHttpTransport();
        return (transport: transport, close: transport.close);
      };
    });

/// Fresh isolated session composition for one foreground run.
final mainForegroundRelayProvider = FutureProvider.autoDispose
    .family<({EncryptedRelayFacade relay, KeyLifecycleFacade keys})?, Object>((
      ref,
      run,
    ) async {
      var disposed = false;
      final owned = ref.read(mainForegroundTransportFactoryProvider)();
      final transport = owned.transport;
      ref.onDispose(() {
        disposed = true;
        owned.close();
      });
      final account = ref.read(accountSessionFacadeProvider);
      final tokens = await account.tokenStore.read();
      if (disposed || tokens == null) return null;
      final fence = await account.captureAuthenticatedSession(
        userId: tokens.userId,
        deviceId: tokens.deviceId,
      );
      if (disposed || fence == null) return null;
      Future<String> token() async {
        if (disposed || !await account.authenticatedSessionCurrent(fence)) {
          throw const RelayMailboxException('AUTH_SESSION_EXPIRED');
        }
        final current = await account.tokenStore.read();
        if (disposed ||
            current == null ||
            !await account.authenticatedSessionCurrent(fence)) {
          throw const RelayMailboxException('AUTH_SESSION_EXPIRED');
        }
        return current.accessToken;
      }

      final keys = KeyLifecycleFacade(
        userId: tokens.userId,
        deviceId: tokens.deviceId,
        vault: DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId),
        gateway: HttpKeyLifecycleGateway(transport),
        accessToken: token,
      );
      ref.onDispose(keys.stopScheduling);
      final mailbox = RelayMailboxFacade(
        userId: tokens.userId,
        deviceId: tokens.deviceId,
        gateway: RelayMailboxGateway(transport),
        accessToken: token,
      );
      return (
        relay: EncryptedRelayFacade(
          keys: keys,
          mailbox: mailbox,
          dao: SyncPersistenceDao(),
          sessionCurrent: () async =>
              !disposed && await account.authenticatedSessionCurrent(fence),
        ),
        keys: keys,
      );
    });
