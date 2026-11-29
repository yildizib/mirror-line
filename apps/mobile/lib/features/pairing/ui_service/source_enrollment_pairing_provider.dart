import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/facade/source_enrollment_pairing_composition_provider.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';

/// UI-facing pairing presenter; base transport and key material stay in facade
/// composition.
final sourceEnrollmentPairingPresenterProvider =
    FutureProvider.autoDispose<PairingFlowPresenter?>((ref) async {
      final facade = await ref.watch(
        sourceEnrollmentPairingFacadeProvider.future,
      );
      if (facade == null) return null;
      final presenter = PairingFlowPresenter(
        isMain: false,
        controller: ServerPairingController(
          facade,
          resumeRole: ServerPairingRole.source,
        ),
      );
      ref.onDispose(presenter.dispose);
      return presenter;
    });

/// Main uses the same authenticated key/vault composition and overrides.
final mainPairingPresenterProvider =
    FutureProvider.autoDispose<PairingFlowPresenter?>((ref) async {
      final facade = await ref.watch(
        sourceEnrollmentPairingFacadeProvider.future,
      );
      if (facade == null) return null;
      final presenter = PairingFlowPresenter(
        isMain: true,
        controller: ServerPairingController(
          facade,
          resumeRole: ServerPairingRole.main,
        ),
      );
      ref.onDispose(presenter.dispose);
      return presenter;
    });

/// Invalidate the failed dependency as well as the presenter: invalidating only
/// the latter can otherwise reuse a cached composition error.
void retryPairingPresenter(WidgetRef ref, {required bool isMain}) {
  ref.invalidate(sourceEnrollmentPairingFacadeProvider);
  if (isMain) {
    ref.invalidate(mainPairingPresenterProvider);
  } else {
    ref.invalidate(sourceEnrollmentPairingPresenterProvider);
  }
}
