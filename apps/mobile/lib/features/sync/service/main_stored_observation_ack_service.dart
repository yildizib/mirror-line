import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';

enum MainStoredObservationAckResult { acknowledged, noSelection }

/// Unwired exact-item operation from one fresh page. It grants no page or
/// cursor authority. A no-selection result does not establish a prior ACK.
final class MainStoredObservationAckService {
  MainStoredObservationAckService({required EncryptedRelayFacade relay})
    : // Keep the Facade dependency private.
      // ignore: prefer_initializing_formals
      _relay = relay;
  final EncryptedRelayFacade _relay;
  bool _busy = false;

  Future<MainStoredObservationAckResult> acknowledge({
    String? cursor,
    required UnifiedObservationItem? Function(List<UnifiedObservationItem>)
    select,
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorizeObservation,
    required bool Function() sessionCurrent,
  }) async {
    if (_busy) throw StateError('Stored observation ACK already running.');
    _busy = true;
    try {
      Future<void> check() async {
        if (!sessionCurrent()) throw StateError('Main session unavailable.');
        await beforeRequest();
        if (!sessionCurrent()) throw StateError('Main session unavailable.');
      }

      await check();
      final page = await _relay.scanUnifiedObservationPage(
        cursor: cursor,
        beforeRequest: check,
      );
      await check();
      final item = select(page.items);
      await check();
      if (item == null) return MainStoredObservationAckResult.noSelection;
      if (!page.items.any((candidate) => identical(candidate, item)) ||
          (item.kind != UnifiedObservationKind.incomingCall &&
              item.kind != UnifiedObservationKind.incomingSms)) {
        throw StateError('Selected observation unavailable.');
      }
      final scanned = await _relay.bindUnifiedObservation(
        item,
        beforeRequest: check,
      );
      await check();
      await _relay.acknowledgeStoredObservation(
        scanned,
        admissionCurrent: sessionCurrent,
        authorize:
            ({
              required envelope,
              required observedAt,
              required notAfter,
              required purpose,
            }) async {
              await check();
              final allowed = await authorizeObservation(
                envelope: envelope,
                observedAt: observedAt,
                notAfter: notAfter,
                purpose: purpose,
              );
              await check();
              return allowed;
            },
      );
      await check();
      return MainStoredObservationAckResult.acknowledged;
    } finally {
      _busy = false;
    }
  }
}
