import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/service/legacy_pairing_service.dart';
import 'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart';

class _Pairing implements LegacyPairingService {
  final roles = <String>[];
  bool fail = false;
  @override
  Future<void> selectRole(String role) async {
    roles.add(role);
    if (fail) throw StateError('unavailable');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('activation requests Source once and reports service failure', () async {
    final pairing = _Pairing();
    final container = ProviderContainer(
      overrides: [legacyPairingServiceProvider.overrideWithValue(pairing)],
    );
    addTearDown(container.dispose);
    final action = container.read(sourceRoleActivationControllerProvider);
    expect(await action.activate(), SourceRoleActivationResult.activated);
    expect(pairing.roles, ['source']);
    pairing.fail = true;
    expect(await action.activate(), SourceRoleActivationResult.unavailable);
    expect(pairing.roles, ['source', 'source']);
  });
}
