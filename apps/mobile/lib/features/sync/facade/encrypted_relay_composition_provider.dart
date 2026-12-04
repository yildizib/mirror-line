import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/main_call_compaction_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_composition_provider.dart';

final encryptedRelayDaoProvider = Provider<SyncPersistenceDao>(
  (ref) => SyncPersistenceDao(),
);

final mainCallCompactionFacadeProvider = Provider<MainCallCompactionFacade>(
  (ref) => MainCallCompactionFacade(dao: ref.watch(encryptedRelayDaoProvider)),
);

final encryptedRelayFacadeProvider =
    FutureProvider.autoDispose<EncryptedRelayFacade?>((ref) async {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      final keysFuture = ref.watch(keyLifecycleFacadeProvider.future);
      final mailboxFuture = ref.watch(relayMailboxFacadeProvider.future);
      final dao = ref.watch(encryptedRelayDaoProvider);
      final tokens = ref.watch(relayMailboxTokenStoreProvider);
      final keys = await keysFuture;
      final mailbox = await mailboxFuture;
      if (disposed ||
          keys == null ||
          mailbox == null ||
          keys.userId != mailbox.userId ||
          keys.deviceId != mailbox.deviceId) {
        return null;
      }
      return EncryptedRelayFacade(
        keys: keys,
        mailbox: mailbox,
        dao: dao,
        sessionCurrent: () async {
          if (disposed) return false;
          final current = await tokens.read();
          return !disposed &&
              current?.userId == mailbox.userId &&
              current?.deviceId == mailbox.deviceId;
        },
      );
    });
