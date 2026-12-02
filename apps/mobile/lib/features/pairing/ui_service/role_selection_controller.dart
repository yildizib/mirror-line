import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';

final roleSelectionControllerProvider = Provider<RoleSelectionController>((
  ref,
) {
  return RoleSelectionController(ref);
});

/// Activates a local role through the peer and sync facades.
/// Source enrollment uses this after server pairing completes.
class RoleSelectionController {
  final Ref _ref;

  RoleSelectionController(this._ref);

  Future<void> selectRole(String role) async {
    await _ref.read(peerFacadeProvider.notifier).createPeer(role);
    await _ref.read(syncFacadeProvider.notifier).refresh();
  }
}
