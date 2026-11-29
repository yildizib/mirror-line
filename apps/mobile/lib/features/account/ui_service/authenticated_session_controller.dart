import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart';
import 'package:mirrorline/features/sync/ui_service/relay_test_controller.dart';

/// Coordinates signed-in UI teardown without exposing facade or base services
/// to widgets.
class AuthenticatedSessionController {
  AuthenticatedSessionController(this._ref);

  final Ref _ref;

  Future<AccountResult<void>> logout() async {
    _ref.invalidate(relayTestControllerProvider);
    invalidateKeyLifecycleSession(_ref);
    final result = await _ref.read(accountControllerProvider).logout();
    _ref.invalidate(relayTestControllerProvider);
    invalidateKeyLifecycleSession(_ref);
    return result;
  }
}

final authenticatedSessionControllerProvider =
    Provider<AuthenticatedSessionController>(
      (ref) => AuthenticatedSessionController(ref),
    );
