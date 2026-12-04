// ignore_for_file: prefer_initializing_formals

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/service/main_observation_policy_service.dart';
import 'package:mirrorline/features/sync/facade/main_call_compaction_facade.dart';
import 'package:mirrorline/features/sync/service/main_call_scoped_compaction_service.dart';
import 'package:mirrorline/features/sync/service/main_selected_call_update_service.dart';

enum MainObservationCheckStatus {
  quiescent,
  complete,
  more,
  cursorReset,
  superseded,
  blockedCallUpdate,
  blockedUnowned,
}

class MainObservationCheckResult {
  const MainObservationCheckResult(this.status, this.pages, this.processed);
  final MainObservationCheckStatus status;
  final int pages, processed;
}

/// Bounded operation. It never schedules polling or uses LAN.
/// Every bounded pull starts at the mailbox head; no shared cursor is read or
/// changed. Quiescent describes only one fresh empty pull.
final mainObservationReceiveServiceProvider =
    Provider.autoDispose<MainObservationReceiveService>((ref) {
      final relay = ref.watch(encryptedRelayFacadeProvider.future);
      final policy = ref.read(mainObservationPolicyServiceProvider);
      var disposed = false;
      ref.onDispose(() => disposed = true);
      return MainObservationReceiveService(
        relay: () => relay,
        policy: policy,
        compactor: ref.read(mainCallCompactionFacadeProvider),
        alive: () => !disposed,
      );
    });

class MainObservationReceiveService {
  MainObservationReceiveService({
    required Future<EncryptedRelayFacade?> Function() relay,
    required MainObservationPolicyService policy,
    MainCallCompactionFacade? compactor,
    bool Function()? alive,
  }) : _relay = relay,
       _policy = policy,
       _compactor = compactor,
       _alive = alive ?? _alwaysAlive;
  final Future<EncryptedRelayFacade?> Function() _relay;
  final MainObservationPolicyService _policy;
  final MainCallCompactionFacade? _compactor;
  final bool Function() _alive;
  static bool _alwaysAlive() => true;
  bool _busy = false;
  static final _activeOwners = <(String, String)>{};
  Future<MainObservationCheckResult> checkNow({
    int maxPages = 20,
    bool Function()? current,
  }) async {
    if (maxPages < 1 || maxPages > 20) {
      throw ArgumentError('Invalid page budget');
    }
    if (_busy) throw StateError('Observation check already running');
    _busy = true;
    try {
      return await _checkNow(maxPages, current ?? _alwaysAlive);
    } finally {
      _busy = false;
    }
  }

  Future<MainObservationCheckResult> _checkNow(
    int maxPages,
    bool Function() current,
  ) async {
    if (!_alive() || !current()) {
      throw StateError('Observation check unavailable');
    }
    final relay = await _relay();
    if (!_alive() || !current() || relay == null) {
      throw StateError('Observation check unavailable');
    }
    final owner = (relay.ownerUserId, relay.ownerDeviceId);
    if (!_activeOwners.add(owner)) {
      throw StateError('Observation check already running');
    }
    try {
      return await _checkOwner(relay, maxPages, current);
    } finally {
      _activeOwners.remove(owner);
    }
  }

  Future<MainObservationCheckResult> _checkOwner(
    EncryptedRelayFacade relay,
    int maxPages,
    bool Function() current,
  ) async {
    final policy = await _policy.capture(
      ownerUserId: relay.ownerUserId,
      ownerDeviceId: relay.ownerDeviceId,
    );
    if (!_alive() || !current() || policy == null) {
      throw StateError('Observation check unavailable');
    }
    Future<void> beforeRequest() async {
      if (!_alive() || !current()) {
        throw StateError('Observation check unavailable');
      }
      await policy.beforeRequest();
      if (!_alive() || !current()) {
        throw StateError('Observation check unavailable');
      }
    }

    var pages = 0;
    var processed = 0;
    final completed = <String>{};
    bool sessionCurrent() => _alive() && current() && policy.localCurrent();
    while (pages < maxPages) {
      await beforeRequest();
      final page = await relay.scanUnifiedObservationPage(
        beforeRequest: beforeRequest,
      );
      pages++;
      await beforeRequest();
      if (page.items.isEmpty) {
        return MainObservationCheckResult(
          MainObservationCheckStatus.quiescent,
          pages,
          processed,
        );
      }
      for (final item in page.items) {
        if (item.kind == UnifiedObservationKind.unknown ||
            item.kind == UnifiedObservationKind.unrelated) {
          return MainObservationCheckResult(
            MainObservationCheckStatus.blockedUnowned,
            pages,
            processed,
          );
        }
        final receipt = relay.unifiedReceiptIdentity(item);
        if (completed.contains(receipt)) {
          throw StateError('Mailbox made no progress');
        }
        if (item.kind == UnifiedObservationKind.callStatus ||
            item.kind == UnifiedObservationKind.callInfo) {
          if (_compactor == null) {
            return MainObservationCheckResult(
              MainObservationCheckStatus.blockedCallUpdate,
              pages,
              processed,
            );
          }
          final selected = MainSelectedCallUpdateService(
            relay: relay,
            compaction: MainCallScopedCompactionService(
              relay: relay,
              compactor: _compactor,
            ),
          );
          final update = await selected.process(
            capturedItem: item,
            blockOnAnyGap: true,
            select: (_) => null,
            beforeRequest: beforeRequest,
            authorizeUpdate: policy.authorizeCallUpdate,
            authorizeCompaction: policy.authorizeCompaction,
            sessionCurrent: sessionCurrent,
          );
          if (update != MainSelectedCallUpdateResult.acknowledged) {
            return MainObservationCheckResult(
              MainObservationCheckStatus.blockedCallUpdate,
              pages,
              processed,
            );
          }
        } else {
          final scanned = await relay.bindUnifiedObservation(
            item,
            beforeRequest: beforeRequest,
          );
          final result = await relay.processObservation(
            scanned,
            authorize: policy.authorize,
            admissionCurrent: sessionCurrent,
          );
          if (result == ReplayDisposition.conflict) {
            throw StateError('Observation replay conflict');
          }
        }
        await beforeRequest();
        completed.add(receipt);
        processed++;
        if (item.kind == UnifiedObservationKind.callStatus ||
            item.kind == UnifiedObservationKind.callInfo) {
          break;
        }
      }
    }
    return MainObservationCheckResult(
      MainObservationCheckStatus.more,
      pages,
      processed,
    );
  }
}
