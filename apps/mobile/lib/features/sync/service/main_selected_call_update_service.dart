import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/main_call_compaction_facade.dart';
import 'package:mirrorline/features/sync/service/main_call_scoped_compaction_service.dart';

enum MainSelectedCallUpdateResult {
  acknowledged,
  noSelection,
  blockedUnowned,
  blockedGap,
  staleOrBackpressure,
  compactedPolicyChanged,
  unresolved,
}

/// Unwired one-item operation. It returns no page or cursor authority. Every
/// attempt scans afresh; a lost ACK response remains uncertain.
final class MainSelectedCallUpdateService {
  MainSelectedCallUpdateService({
    required EncryptedRelayFacade relay,
    required MainCallScopedCompactionService compaction,
  }) : // Keep Facade and Service dependencies private.
       // ignore: prefer_initializing_formals
       _relay = relay,
       // ignore: prefer_initializing_formals
       _compaction = compaction;

  final EncryptedRelayFacade _relay;
  final MainCallScopedCompactionService _compaction;
  bool _busy = false;

  Future<MainSelectedCallUpdateResult> process({
    String? cursor,
    required UnifiedObservationItem? Function(List<UnifiedObservationItem>)
    select,
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorizeUpdate,
    required Future<bool> Function({
      required String ownerUserId,
      required String mainDeviceId,
      required String sourceDeviceId,
    })
    authorizeCompaction,
    required bool Function() sessionCurrent,
  }) async {
    if (_busy) throw StateError('Update processing already running.');
    _busy = true;
    try {
      Future<void> check() async {
        if (!sessionCurrent()) throw StateError('Main session unavailable.');
        await beforeRequest();
        if (!sessionCurrent()) throw StateError('Main session unavailable.');
      }

      Future<bool> fenced({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async {
        await check();
        final allowed = await authorizeUpdate(
          envelope: envelope,
          observedAt: observedAt,
          notAfter: notAfter,
          purpose: purpose,
        );
        await check();
        return allowed;
      }

      await check();
      final page = await _relay.scanUnifiedObservationPage(
        cursor: cursor,
        beforeRequest: check,
      );
      await check();
      if (page.items.any(
        (item) =>
            item.kind == UnifiedObservationKind.unknown ||
            item.kind == UnifiedObservationKind.unrelated,
      )) {
        return MainSelectedCallUpdateResult.blockedUnowned;
      }
      final item = select(page.items);
      await check();
      if (item == null) return MainSelectedCallUpdateResult.noSelection;
      if (!page.items.any((candidate) => identical(candidate, item)) ||
          (item.kind != UnifiedObservationKind.callStatus &&
              item.kind != UnifiedObservationKind.callInfo)) {
        throw StateError('Selected update unavailable.');
      }
      final scanned = await _relay.bindUnifiedObservation(
        item,
        beforeRequest: check,
      );
      await check();
      final staged = await _relay.stageScannedCallUpdateWithScope(
        scanned,
        authorize: fenced,
        admissionCurrent: sessionCurrent,
      );
      await check();
      if (staged.disposition == ReplayDisposition.conflict ||
          staged.scope == null) {
        throw StateError('Update staging conflict.');
      }
      final compacted = await _compaction.compact(
        scope: staged.scope!,
        ownerUserId: _relay.ownerUserId,
        sessionCurrent: sessionCurrent,
        authorize:
            ({
              required ownerUserId,
              required mainDeviceId,
              required sourceDeviceId,
            }) async {
              await check();
              final allowed = await authorizeCompaction(
                ownerUserId: ownerUserId,
                mainDeviceId: mainDeviceId,
                sourceDeviceId: sourceDeviceId,
              );
              await check();
              return allowed;
            },
      );
      if (compacted == MainCallCompactionResult.compactedPolicyChanged) {
        return MainSelectedCallUpdateResult.compactedPolicyChanged;
      }
      await check();
      if (compacted == MainCallCompactionResult.staleOrBackpressure) {
        return MainSelectedCallUpdateResult.staleOrBackpressure;
      }
      final evidence = await _relay.inspectConsumedCallUpdate(
        scanned,
        authorize: fenced,
        admissionCurrent: sessionCurrent,
      );
      await check();
      if (evidence != ConsumedCallUpdateEvidence.verifiedConsumed) {
        return compacted == MainCallCompactionResult.compactedWithGap ||
                compacted == MainCallCompactionResult.blockedGap
            ? MainSelectedCallUpdateResult.blockedGap
            : MainSelectedCallUpdateResult.unresolved;
      }
      await _relay.acknowledgeConsumedCallUpdate(
        scanned,
        authorize: fenced,
        admissionCurrent: sessionCurrent,
      );
      await check();
      return MainSelectedCallUpdateResult.acknowledged;
    } finally {
      _busy = false;
    }
  }
}
