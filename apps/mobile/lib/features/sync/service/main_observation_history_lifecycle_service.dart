import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';

/// Local account mutation intents. Remote role changes require revalidation.
final mainObservationHistoryInvalidationsProvider = Provider<Stream<void>>(
  (ref) => ref.watch(accountSessionFacadeProvider).sessionChanges,
);
