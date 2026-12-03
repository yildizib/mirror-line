import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';

enum MainConsumedCallUpdateAckResult { acknowledged, noSelection }

/// Unwired exact-item operation. Caller selects explicitly from one fresh
/// page and supplies current Main role/trust policy plus a session fence. It
/// grants no page-completion or cursor permission and never stages or compacts.
final class MainConsumedCallUpdateAckService {
  MainConsumedCallUpdateAckService({required EncryptedRelayFacade relay})
    : // Keep the Facade dependency private.
      // ignore: prefer_initializing_formals
      _relay = relay;
  final EncryptedRelayFacade _relay;
  bool _busy = false;

  Future<MainConsumedCallUpdateAckResult> acknowledge({
    String? cursor,
    required UnifiedObservationItem? Function(List<UnifiedObservationItem>)
    select,
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorizeCallUpdate,
    required bool Function() sessionCurrent,
  }) async {
    if (_busy) throw StateError('Call update ACK already running.');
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
      if (item == null) return MainConsumedCallUpdateAckResult.noSelection;
      if (!page.items.any((candidate) => identical(candidate, item)) ||
          (item.kind != UnifiedObservationKind.callStatus &&
              item.kind != UnifiedObservationKind.callInfo)) {
        throw StateError('Selected call update unavailable.');
      }
      final scanned = await _relay.bindUnifiedObservation(
        item,
        beforeRequest: check,
      );
      await check();
      await _relay.acknowledgeConsumedCallUpdate(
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
              final allowed = await authorizeCallUpdate(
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
      return MainConsumedCallUpdateAckResult.acknowledged;
    } finally {
      _busy = false;
    }
  }
}
