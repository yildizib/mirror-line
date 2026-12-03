import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/main_observation_history_composition_provider.dart';
import 'package:mirrorline/features/sync/service/main_call_observation_history_service.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';

/// Read-only, session-bound composition. A captured reader checks the remote
/// Main role and local session on each read. Disposing this provider does not
/// revoke an already captured reader while that authenticated session remains.
final mainCallObservationHistoryServiceProvider =
    Provider<MainCallObservationHistoryService?>(
      (ref) => MainCallObservationHistoryService(
        ref.watch(mainCallObservationHistoryFacadeProvider),
      ),
    );
final mainSmsObservationHistoryServiceProvider =
    Provider<MainSmsObservationHistoryService?>(
      (ref) => MainSmsObservationHistoryService(
        ref.watch(mainSmsObservationHistoryFacadeProvider),
      ),
    );
