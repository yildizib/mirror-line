import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/pairing/service/legacy_pairing_service.dart';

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
    await _ref.read(legacyPairingServiceProvider).selectRole(role);
  }
}
