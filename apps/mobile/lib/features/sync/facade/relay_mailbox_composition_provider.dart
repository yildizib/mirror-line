import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/base/secure_account_token_store.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/base/io_account_http_transport.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';

final relayMailboxTokenStoreProvider = Provider<AccountTokenStore>(
  (ref) => SecureAccountTokenStore(),
);

final relayMailboxTransportProvider =
    Provider.autoDispose<AccountHttpTransport>((ref) {
      final transport = IoAccountHttpTransport();
      ref.onDispose(transport.close);
      return transport;
    });

final relayMailboxFacadeProvider =
    FutureProvider.autoDispose<RelayMailboxFacade?>((ref) async {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      final store = ref.watch(relayMailboxTokenStoreProvider);
      final tokens = await store.read();
      if (disposed || tokens == null) return null;
      return RelayMailboxFacade(
        userId: tokens.userId,
        deviceId: tokens.deviceId,
        gateway: RelayMailboxGateway(ref.watch(relayMailboxTransportProvider)),
        accessToken: () async {
          if (disposed) {
            throw const RelayMailboxException('AUTH_SESSION_EXPIRED');
          }
          final current = await store.read();
          if (disposed ||
              current == null ||
              current.userId != tokens.userId ||
              current.deviceId != tokens.deviceId) {
            throw const RelayMailboxException('AUTH_SESSION_EXPIRED');
          }
          return current.accessToken;
        },
      );
    });
