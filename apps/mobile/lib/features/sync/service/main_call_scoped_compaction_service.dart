import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/main_call_compaction_facade.dart';

/// Unwired compaction of one explicitly selected, verified routing scope.
/// The scope is not authorization: the caller supplies current scoped policy
/// and the same captured session fence used during staging. No ACK or cursor.
final class MainCallScopedCompactionService {
  MainCallScopedCompactionService({
    required EncryptedRelayFacade relay,
    required MainCallCompactionFacade compactor,
  }) : // Keep Facade dependencies private.
       // ignore: prefer_initializing_formals
       _relay = relay,
       // ignore: prefer_initializing_formals
       _compactor = compactor;

  final EncryptedRelayFacade _relay;
  final MainCallCompactionFacade _compactor;

  Future<MainCallCompactionResult> compact({
    required VerifiedMainCallScope scope,
    required String ownerUserId,
    required bool Function() sessionCurrent,
    required Future<bool> Function({
      required String ownerUserId,
      required String mainDeviceId,
      required String sourceDeviceId,
    })
    authorize,
  }) async {
    final fields = await _relay.resolveVerifiedMainCallScope(
      scope,
      ownerUserId: ownerUserId,
      sessionCurrent: sessionCurrent,
    );
    return _compactor.compact(
      userId: fields.ownerUserId,
      mainDeviceId: fields.mainDeviceId,
      sourceDeviceId: fields.sourceDeviceId,
      callId: fields.callId,
      sessionCurrent: sessionCurrent,
      authorize: () => authorize(
        ownerUserId: fields.ownerUserId,
        mainDeviceId: fields.mainDeviceId,
        sourceDeviceId: fields.sourceDeviceId,
      ),
    );
  }
}
