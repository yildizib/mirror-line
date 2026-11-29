import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';

/// UI-service boundary for account widgets; no base HTTP/storage imports.
final accountControllerProvider = Provider<AccountController>((ref) {
  final controller = AccountController(ref.read(accountSessionFacadeProvider));
  ref.onDispose(controller.dispose);
  return controller;
});
