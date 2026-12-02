import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_controller.dart';
import 'package:mirrorline/features/pairing/facade/pairing_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';

class _Pairing extends PairingFacade {
  _Pairing(super.ref);
  final pending = Completer<bool>();
  @override
  Future<bool> acceptCurrentRequest({required String myIp}) => pending.future;
}

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync() : super(false);
  int refreshes = 0;
  @override
  Future<SyncRefreshOutcome> refresh() async {
    refreshes++;
    return SyncRefreshOutcome.success;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final outcome in [true, false]) {
    test(
      'refresh follows completed accept only when socket exists: $outcome',
      () async {
        late _Pairing pairing;
        final sync = _Sync();
        final container = ProviderContainer(
          overrides: [
            pairingFacadeProvider.overrideWith(
              (ref) => pairing = _Pairing(ref),
            ),
            syncFacadeProvider.overrideWith((ref) => sync),
          ],
        );
        addTearDown(container.dispose);
        final result = container
            .read(pairingControllerProvider)
            .acceptPairingRequest();
        expect(sync.refreshes, 0);
        pairing.pending.complete(outcome);
        expect(await result, outcome);
        expect(sync.refreshes, outcome ? 1 : 0);
      },
    );
  }
  test('failed accept propagates without refresh', () async {
    late _Pairing pairing;
    final sync = _Sync();
    final container = ProviderContainer(
      overrides: [
        pairingFacadeProvider.overrideWith((ref) => pairing = _Pairing(ref)),
        syncFacadeProvider.overrideWith((ref) => sync),
      ],
    );
    addTearDown(container.dispose);
    final result = container
        .read(pairingControllerProvider)
        .acceptPairingRequest();
    pairing.pending.completeError(StateError('failure'));
    await expectLater(result, throwsStateError);
    expect(sync.refreshes, 0);
  });
}
