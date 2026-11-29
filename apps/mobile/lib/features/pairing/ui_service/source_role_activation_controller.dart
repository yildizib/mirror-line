import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/pairing/ui_service/role_selection_controller.dart';

enum SourceRoleActivationResult { activated, unavailable }

abstract interface class SourceRoleActivator {
  Future<SourceRoleActivationResult> activate();
}

class SourceRoleActivationController implements SourceRoleActivator {
  SourceRoleActivationController(this._roles);

  final RoleSelectionController _roles;

  @override
  Future<SourceRoleActivationResult> activate() async {
    try {
      await _roles.selectRole('source');
      return SourceRoleActivationResult.activated;
    } catch (_) {
      return SourceRoleActivationResult.unavailable;
    }
  }
}

final sourceRoleActivationControllerProvider = Provider<SourceRoleActivator>(
  (ref) =>
      SourceRoleActivationController(ref.read(roleSelectionControllerProvider)),
);
