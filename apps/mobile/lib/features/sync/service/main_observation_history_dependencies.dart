import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/main_call_observation_history_service.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';

/// Unwired until a scoped account composition is provided.
final mainCallObservationHistoryServiceProvider =
    Provider<MainCallObservationHistoryService?>((ref) => null);
final mainSmsObservationHistoryServiceProvider =
    Provider<MainSmsObservationHistoryService?>((ref) => null);
