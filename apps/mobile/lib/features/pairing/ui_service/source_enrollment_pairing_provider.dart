import 'package:flutter_riverpod/flutter_riverpod.dart';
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
        controller: ServerPairingController(facade),
      );
      ref.onDispose(presenter.dispose);
      return presenter;
    });
