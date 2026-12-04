import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';

/// Local account mutation intents. Remote role changes require revalidation.
final mainObservationHistoryInvalidationsProvider = Provider<Stream<void>>(
  (ref) => ref.watch(accountSessionFacadeProvider).sessionChanges,
);

/// Also fences a pushed SMS history route when local role changes.
final mainSmsHistoryInvalidationsProvider = Provider.autoDispose<Stream<void>>((
  ref,
) {
  final changes = StreamController<void>.broadcast(sync: true);
  final account = ref
      .watch(mainObservationHistoryInvalidationsProvider)
      .listen((_) => changes.add(null));
  ref.listen(peerFacadeProvider, (previous, next) {
    if (previous?.role == 'main' && next?.role != 'main') {
      changes.add(null);
    }
  });
  ref.onDispose(() {
    account.cancel();
    changes.close();
  });
  return changes.stream;
});
