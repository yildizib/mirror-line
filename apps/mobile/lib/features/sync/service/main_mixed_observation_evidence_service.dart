import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';

enum MainMixedEvidenceStatus { locallyVerified, unresolved, blockedUnowned }

/// A volatile local observation. It grants no ACK or cursor authority.
final class MainMixedEvidenceResult {
  const MainMixedEvidenceResult({
    required this.status,
    required this.examined,
    required this.verified,
    required this.unresolved,
  });

  final MainMixedEvidenceStatus status;
  final int examined, verified, unresolved;
}

/// Inspects one fresh unified page in raw order without mailbox side effects.
/// Caller owns current scoped policies and the captured local session fence.
final class MainMixedObservationEvidenceService {
  MainMixedObservationEvidenceService({required EncryptedRelayFacade relay})
    : // Keep the Facade dependency private.
      // ignore: prefer_initializing_formals
      _relay = relay;

  final EncryptedRelayFacade _relay;
  bool _busy = false;

  Future<MainMixedEvidenceResult> inspect({
    String? cursor,
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorizeObservation,
    required ObservationAuthorization authorizeCallUpdate,
    required bool Function() sessionCurrent,
  }) async {
    if (_busy) throw StateError('Evidence inspection already running.');
    _busy = true;
    try {
      Future<void> check() async {
        if (!sessionCurrent()) throw StateError('Main session unavailable.');
        await beforeRequest();
        if (!sessionCurrent()) throw StateError('Main session unavailable.');
      }

      ObservationAuthorization fenced(ObservationAuthorization policy) =>
          ({
            required envelope,
            required observedAt,
            required notAfter,
            required purpose,
          }) async {
            await check();
            final allowed = await policy(
              envelope: envelope,
              observedAt: observedAt,
              notAfter: notAfter,
              purpose: purpose,
            );
            await check();
            return allowed;
          };

      await check();
      final page = await _relay.scanUnifiedObservationPage(
        cursor: cursor,
        beforeRequest: check,
      );
      await check();
      var examined = 0;
      var verified = 0;
      var unresolved = 0;
      for (final item in page.items) {
        await check();
        if (item.kind == UnifiedObservationKind.unknown ||
            item.kind == UnifiedObservationKind.unrelated) {
          return MainMixedEvidenceResult(
            status: MainMixedEvidenceStatus.blockedUnowned,
            examined: examined,
            verified: verified,
            unresolved: unresolved,
          );
        }
        if (!_relay.unifiedObservationReceiptCurrent(item)) {
          throw StateError('Evidence receipt expired.');
        }
        final scanned = await _relay.bindUnifiedObservation(
          item,
          beforeRequest: check,
        );
        await check();
        final bool valid;
        switch (item.kind) {
          case UnifiedObservationKind.incomingCall:
            valid =
                await _relay.inspectCallObservation(
                  scanned,
                  authorize: fenced(authorizeObservation),
                  admissionCurrent: sessionCurrent,
                ) ==
                CallObservationEvidence.verifiedLocal;
          case UnifiedObservationKind.incomingSms:
            valid =
                await _relay.inspectSmsObservation(
                  scanned,
                  authorize: fenced(authorizeObservation),
                  admissionCurrent: sessionCurrent,
                ) ==
                SmsObservationEvidence.verifiedLocal;
          case UnifiedObservationKind.callStatus:
          case UnifiedObservationKind.callInfo:
            valid =
                await _relay.inspectConsumedCallUpdate(
                  scanned,
                  authorize: fenced(authorizeCallUpdate),
                  admissionCurrent: sessionCurrent,
                ) ==
                ConsumedCallUpdateEvidence.verifiedConsumed;
          case UnifiedObservationKind.unknown:
          case UnifiedObservationKind.unrelated:
            throw StateError('Unowned evidence item.');
        }
        await check();
        examined++;
        if (valid) {
          verified++;
        } else {
          unresolved++;
        }
      }
      await check();
      return MainMixedEvidenceResult(
        status: unresolved == 0
            ? MainMixedEvidenceStatus.locallyVerified
            : MainMixedEvidenceStatus.unresolved,
        examined: examined,
        verified: verified,
        unresolved: unresolved,
      );
    } finally {
      _busy = false;
    }
  }
}
