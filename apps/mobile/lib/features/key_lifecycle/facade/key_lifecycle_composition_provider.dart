import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/base/secure_account_token_store.dart';
import 'package:mirrorline/features/account/base/io_account_http_transport.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_gateway.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';

final keyLifecycleTokenStoreProvider = Provider<AccountTokenStore>(
  (ref) => SecureAccountTokenStore(),
);

final keyLifecycleTransportProvider =
    Provider.autoDispose<AccountHttpTransport>((ref) {
      final transport = IoAccountHttpTransport();
      ref.onDispose(transport.close);
      return transport;
    });

final keyLifecycleFacadeProvider =
    FutureProvider.autoDispose<KeyLifecycleFacade?>((ref) async {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      final store = ref.watch(keyLifecycleTokenStoreProvider);
      final tokens = await store.read();
      if (disposed || tokens == null) return null;
      final transport = ref.watch(keyLifecycleTransportProvider);
      final facade = KeyLifecycleFacade(
        userId: tokens.userId,
        deviceId: tokens.deviceId,
        vault: DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId),
        gateway: HttpKeyLifecycleGateway(transport),
        accessToken: () async {
          if (disposed) {
            throw const KeyLifecycleException('AUTH_SESSION_EXPIRED');
          }
          final current = await store.read();
          if (disposed ||
              current == null ||
              current.userId != tokens.userId ||
              current.deviceId != tokens.deviceId) {
            throw const KeyLifecycleException('AUTH_SESSION_EXPIRED');
          }
          return current.accessToken;
        },
      );
      ref.onDispose(facade.stopScheduling);
      return facade;
    });
