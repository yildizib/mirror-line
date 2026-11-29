import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller.dart';

void invalidateKeyLifecycleSession(Ref ref) {
  ref.invalidate(keyLifecycleControllerProvider);
  ref.invalidate(keyLifecycleFacadeProvider);
}

/// UI-only lifecycle controller. Null represents signed-out composition.
final keyLifecycleControllerProvider =
    FutureProvider.autoDispose<KeyLifecycleController?>((ref) async {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      final facade = await ref.watch(keyLifecycleFacadeProvider.future);
      if (disposed || facade == null) return null;
      final controller = KeyLifecycleController(
        KeyLifecycleFacadeActions(facade),
      );
      ref.onDispose(() {
        controller.dispose();
        facade.stopScheduling();
      });
      facade.startScheduling(onFailure: controller.reportBackgroundFailure);
      return controller;
    });
