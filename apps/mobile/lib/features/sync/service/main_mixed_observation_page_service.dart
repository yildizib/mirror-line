import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';
import 'package:mirrorline/features/sync/service/main_observation_lookahead_service.dart';

enum MainMixedPageStatus { complete, blockedCallUpdate, blockedUnowned }

/// A volatile result. [nextCursor] is not committed and must not be treated
/// as permission to advance the shared mailbox cursor.
final class MainMixedPageResult {
  const MainMixedPageResult({
    required this.status,
    required this.observations,
    required this.updates,
    required this.nextCursor,
  });
  final MainMixedPageStatus status;
  final int observations, updates;
  final String? nextCursor;
}

/// Unwired operation. Caller owns scoped Main/Source policy and the captured
/// session fence. No cursor CAS, update ACK, compaction or LAN fallback.
final class MainMixedObservationPageService {
  MainMixedObservationPageService({required EncryptedRelayFacade relay})
    : // Keep the Facade dependency private.
      // ignore: prefer_initializing_formals
      _relay = relay;
  final EncryptedRelayFacade _relay;
  bool _busy = false;
  static final _activeOwners = <(String, String)>{};

  Future<T> _exclusive<T>(Future<T> Function() work) async {
    if (_busy) throw StateError('Mixed page already running.');
    final owner = (_relay.ownerUserId, _relay.ownerDeviceId);
    if (!_activeOwners.add(owner)) {
      throw StateError('Mixed page already running.');
    }
    _busy = true;
    try {
      return await work();
    } finally {
      _busy = false;
      _activeOwners.remove(owner);
    }
  }

  Future<MainMixedPageResult> process({
    String? cursor,
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorizeObservation,
    required ObservationAuthorization authorizeCallUpdate,
    required bool Function() sessionCurrent,
  }) => _exclusive(() async {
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
    return _processItems(
      page.items,
      nextCursor: page.nextCursor,
      check: check,
      authorizeObservation: authorizeObservation,
      authorizeCallUpdate: authorizeCallUpdate,
      sessionCurrent: sessionCurrent,
    );
  });

  /// Processes a complete captured lookahead in raw order without another
  /// pull. It is single-use even on failure; retry requires a fresh scan from
  /// the durable cursor. No captured continuation is returned or committed.
  Future<MainMixedPageResult> processCaptured({
    required MainLookaheadResult captured,
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorizeObservation,
    required ObservationAuthorization authorizeCallUpdate,
    required bool Function() sessionCurrent,
  }) => _exclusive(() async {
    if (!captured.claimFor(
      owner: _relay,
      beforeRequest: beforeRequest,
      sessionCurrent: sessionCurrent,
    )) {
      throw StateError('Captured lookahead unavailable.');
    }
    Future<void> check() async {
      if (!sessionCurrent()) throw StateError('Main session unavailable.');
      await beforeRequest();
      if (!sessionCurrent()) throw StateError('Main session unavailable.');
    }

    await check();
    final items = [for (final page in captured.pages) ...page.items];
    // Preflight every exact owner/receipt before the first stage or ACK.
    for (final item in items) {
      await check();
      if (item.kind == UnifiedObservationKind.unknown ||
          item.kind == UnifiedObservationKind.unrelated ||
          !_relay.unifiedObservationReceiptCurrent(item)) {
        throw StateError('Captured item unavailable.');
      }
      await _relay.bindUnifiedObservation(item, beforeRequest: check);
      await check();
    }
    return _processItems(
      items,
      nextCursor: null,
      check: check,
      authorizeObservation: authorizeObservation,
      authorizeCallUpdate: authorizeCallUpdate,
      sessionCurrent: sessionCurrent,
      checkReceipt: true,
    );
  });

  Future<MainMixedPageResult> _processItems(
    List<UnifiedObservationItem> items, {
    required String? nextCursor,
    required Future<void> Function() check,
    required ObservationAuthorization authorizeObservation,
    required ObservationAuthorization authorizeCallUpdate,
    required bool Function() sessionCurrent,
    bool checkReceipt = false,
  }) async {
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
    var observations = 0;
    var updates = 0;
    for (final item in items) {
      await check();
      if (item.kind == UnifiedObservationKind.unknown ||
          item.kind == UnifiedObservationKind.unrelated) {
        return MainMixedPageResult(
          status: MainMixedPageStatus.blockedUnowned,
          observations: observations,
          updates: updates,
          nextCursor: null,
        );
      }
      if (checkReceipt && !_relay.unifiedObservationReceiptCurrent(item)) {
        throw StateError('Captured item expired.');
      }
      final observation = await _relay.bindUnifiedObservation(
        item,
        beforeRequest: check,
      );
      await check();
      final isUpdate =
          item.kind == UnifiedObservationKind.callStatus ||
          item.kind == UnifiedObservationKind.callInfo;
      final result = isUpdate
          ? await _relay.stageScannedCallUpdate(
              observation,
              authorize: fenced(authorizeCallUpdate),
              admissionCurrent: sessionCurrent,
            )
          : await _relay.processObservation(
              observation,
              authorize: fenced(authorizeObservation),
              admissionCurrent: sessionCurrent,
            );
      await check();
      if (result == ReplayDisposition.conflict) {
        throw const RelayMailboxException('ENVELOPE_REPLAYED');
      }
      if (isUpdate) {
        updates++;
      } else {
        observations++;
      }
    }
    await check();
    return MainMixedPageResult(
      status: updates == 0
          ? MainMixedPageStatus.complete
          : MainMixedPageStatus.blockedCallUpdate,
      observations: observations,
      updates: updates,
      nextCursor: nextCursor,
    );
  }
}
