import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/main_call_observation_history_facade.dart';
import 'package:mirrorline/features/sync/facade/main_sms_observation_history_facade.dart';

final mainObservationHistoryKeyLoaderProvider =
    Provider<Future<SecretKey> Function()>(
      (ref) => KeyStore.ensureLocalDatabaseKey,
    );

final mainCallObservationHistoryFacadeProvider =
    Provider<MainCallObservationHistoryFacade>(
      (ref) => MainCallObservationHistoryFacade(
        account: ref.watch(accountSessionFacadeProvider),
        dao: ref.watch(encryptedRelayDaoProvider),
        keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider),
      ),
    );

final mainSmsObservationHistoryFacadeProvider =
    Provider<MainSmsObservationHistoryFacade>(
      (ref) => MainSmsObservationHistoryFacade(
        account: ref.watch(accountSessionFacadeProvider),
        dao: ref.watch(encryptedRelayDaoProvider),
        keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider),
      ),
    );
