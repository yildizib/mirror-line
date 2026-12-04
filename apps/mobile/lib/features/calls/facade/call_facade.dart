// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/calls/base/call_event_dao.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/shared/presentation/message_presentation_extensions.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/base/transport_ports.dart';
import 'package:uuid/uuid.dart';

final callFacadeProvider = StateNotifierProvider<CallFacade, List<CallEvent>>((
  ref,
) {
  final connectionFacade = ref.read(syncFacadeProvider.notifier);
  return CallFacade(
    ref: ref,
    logger: Logger(),
    isSource: () => connectionFacade.isSource,
    sendOrQueue: connectionFacade.sendOrQueue,
    guardedSendOrQueue: (type, payload, current) =>
        connectionFacade.sendOrQueue(type, payload, current: current),
    notify: connectionFacade.notify,
  );
});

/// Derived provider: O(1) lookup by call ID instead of linear search.
final callEventMapProvider = Provider<Map<String, CallEvent>>((ref) {
  final calls = ref.watch(callFacadeProvider);
  return {for (final call in calls) call.id: call};
});

/// Merges the old CallListNotifier (state + DAO ops) and CallEventHandler
/// (native/peer message handling) into one Facade, per issue #39's F1 --
/// they were only ever split because the pre-#39 architecture had no
/// Facade layer to put them in together. Pure delegation, no behavior
/// change: still the same native events, peer messages and send/notify
/// callbacks as before.
class CallFacade extends StateNotifier<List<CallEvent>> {
  final CallEventDao _dao = CallEventDao();
  final Ref _ref;
  final Logger _logger;
  final bool Function() _isSource;
  final SendOrQueue _sendOrQueue;
  final GuardedSendOrQueue? _guardedSendOrQueue;
  final ShowNotification _notify;

  // The Dart-generated id of the call currently ringing (or, once
  // answered, still ongoing) on this Source device. Native reports state
  // *transitions* without an id, so this is how they get matched back to
  // the right CallEvent.
  String? _activeCallId;
  bool _activeCallUsesLegacy = true;
  String? _activeCallGeneration;
  final _nativeCalls = <String, ({String id, bool legacy, int createdAt})>{};
  static final _nativeGenerationPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  // Serializes native call events (Source side only): the previous event
  // must fully complete -- including its awaited `sendCallNotification` /
  // `call_status` peer message -- before the next one starts. Without this,
  // RINGING's `await sendCallNotification` yields to the event loop and the
  // MISSED handler can run re-entrantly, sending `call_status` to the peer
  // before `call_incoming` has actually been written -- leaving the Main
  // device with a call created from `call_incoming` and stuck on "ringing".
  Future<void>? _nativeEventQueue;

  // On the Main side a `call_status` peer message can arrive before the
  // matching `call_incoming` (queued + reordered by the offline queue, or
  // simply delivered out of order). `updateStatus` is a silent no-op when
  // the call id is unknown, and that final status would then be lost
  // forever -- leaving the call showing "ringing". Buffer it here and apply
  // it the moment `call_incoming` creates the call.
  final Map<String, String> _pendingCallStatuses = {};

  // Main-side self-healing watchdog: if a call is still `ringing` after
  // the Source's MISSED `call_status` was lost/delayed (socket died, queue
  // never flushed, the user swiped the ringing notification with no dismiss
  // callback wired), the timer auto-converts it to `missed` locally so the
  // notification isn't frozen on "Çalıyor" forever. Per-call timers, keyed
  // by call id, cancelled on every terminal transition. Local-only: never
  // sends anything to the Source (the Source's MISSED stays authoritative,
  // and a stray `call_rejected` would risk calling `rejectCall` there).
  final Map<String, Timer> _ringingWatchdogs = {};
  static const Duration _ringingWatchdogTimeout = Duration(seconds: 90);

  CallFacade({
    required this._ref,
    required this._logger,
    required this._isSource,
    required this._sendOrQueue,
    GuardedSendOrQueue? guardedSendOrQueue,
    required this._notify,
  }) : _guardedSendOrQueue = guardedSendOrQueue,
       super([]) {
    load();
  }

  // -----------------------------------------------------------------------
  // State (formerly CallListNotifier)
  // -----------------------------------------------------------------------

  int _loadGeneration = 0;

  Future<void> load() async {
    final generation = ++_loadGeneration;
    final events = await _dao.getAll();
    if (mounted && generation == _loadGeneration) state = events;
  }

  Future<List<CallEvent>> loadRecent({
    required int limit,
    DateTime? since,
  }) async {
    return _dao.getRecent(limit: limit, since: since);
  }

  Future<List<CallEvent>> loadOlder({
    required int limit,
    required int offset,
    DateTime? before,
  }) async {
    return _dao.getOlder(limit: limit, offset: offset, before: before);
  }

  /// Upsert: replaces the existing entry if [event.id] is already present
  /// instead of appending a duplicate. Native call events can legitimately
  /// fire more than once for what is logically the same call (see
  /// MirrorLineService's RINGING de-duplication) -- this keeps a stray
  /// repeat from ever showing up as two list entries.
  Future<void> add(CallEvent event) async {
    await _dao.insert(event);
    final exists = state.any((e) => e.id == event.id);
    state = exists
        ? state.map((e) => e.id == event.id ? event : e).toList()
        : [...state, event];
  }

  Future<void> updateStatus(String id, String status) async {
    await _dao.updateStatus(id, status);
    state = state
        .map((e) => e.id == id ? e.copyWith(status: status) : e)
        .toList();
    // Any terminal transition cancels the watchdog -- only `ringing` calls
    // need self-healing; once answered/missed/rejected/ended it's decided.
    if (status != 'ringing') _cancelWatchdog(id);
  }

  /// Patches the caller's number/contact name on an already-tracked call
  /// (see RINGING_UPDATE) without treating it as a new event.
  Future<void> updateCallerInfo(
    String id, {
    String? number,
    String? contactName,
  }) async {
    await _dao.updateCallerInfo(id, number: number, contactName: contactName);
    state = state
        .map(
          (e) => e.id == id
              ? e.copyWith(number: number, contactName: contactName)
              : e,
        )
        .toList();
  }

  Future<void> remove(String id) async {
    _cancelWatchdog(id);
    await _dao.delete(id);
    _forgetNativeCalls({id});
    state = state.where((e) => e.id != id).toList();
  }

  /// Permanently deletes every call in [ids] (used by multi-select clear).
  Future<void> removeMany(Iterable<String> ids) async {
    final idSet = ids.toSet();
    for (final id in idSet) {
      _cancelWatchdog(id);
      await _dao.delete(id);
    }
    _forgetNativeCalls(idSet);
    state = state.where((e) => !idSet.contains(e.id)).toList();
  }

  /// Permanently deletes all calls (used by "clear all" / device reset).
  Future<void> removeAll() async {
    _cancelAllWatchdogs();
    await _dao.deleteAll();
    _nativeCalls.clear();
    _activeCallId = null;
    _activeCallGeneration = null;
    state = [];
  }

  // -----------------------------------------------------------------------
  // Native events (Source device only) -- formerly CallEventHandler
  // -----------------------------------------------------------------------

  /// Public entry point for native call events (Source device only).
  /// Serializes events so a previous transition (notably RINGING's
  /// awaited `sendCallNotification`) fully completes before the next one
  /// (e.g. MISSED) starts -- otherwise the two could interleave and emit
  /// `call_status` to the peer before `call_incoming`, leaving the Main
  /// device with a call stuck on "ringing". See `_nativeEventQueue`.
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
  }) => _queueNativeEvent(data, id: id, now: now);

  /// The guard belongs to the captured route and is rechecked at send/queue.
  Future<void> handleNativeEventGuarded(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required bool Function() current,
  }) => _queueNativeEvent(data, id: id, now: now, current: current);

  Future<void> _queueNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? current,
  }) {
    final previous = _nativeEventQueue;
    final completer = Completer<void>();
    _nativeEventQueue = completer.future;

    Future<void> run() async {
      if (previous != null) await previous;
      if (current != null && !current()) return;
      await _handleNativeEventImpl(data, id: id, now: now, current: current);
    }

    return run()
        .then((_) {
          completer.complete();
        })
        .catchError((Object e, StackTrace st) {
          _logger.e('Native call event error: $e', stackTrace: st);
          completer.complete();
        });
  }

  Future<void> _handleNativeEventImpl(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? current,
  }) async {
    if (current != null && !current()) return;
    final callState = (data['state'] as String?) ?? 'RINGING';
    final hasGeneration = data.containsKey('callGeneration');
    final value = data['callGeneration'];
    if (hasGeneration &&
        (value is! String || !_nativeGenerationPattern.hasMatch(value))) {
      return;
    }
    final generation = hasGeneration ? value as String : null;

    if (callState == 'RINGING') {
      if (generation != null && _nativeCalls.containsKey(generation)) return;
      final event = await _recordNativeRinging(
        data,
        id: id,
        now: now,
        useLegacy: true,
        current: current,
      );
      if (current != null && !current()) return;
      await _sendNative(MessageTypes.callIncoming, {
        'id': event.id,
        'number': event.number,
        if (event.contactName.isNotEmpty) 'contact_name': event.contactName,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }, current);

      return;
    }

    if (generation != null) {
      await _handleCorrelatedNativeTransition(
        data,
        callState,
        generation,
        current,
      );
      return;
    }

    if (_activeCallGeneration != null) return;
    final callId = _activeCallId;
    if (callId == null) return;
    final useLegacy = _activeCallUsesLegacy;

    if (callState == 'RINGING_UPDATE') {
      // Same call, e.g. the number/contact only resolved on a later
      // broadcast -- patch the existing entry, don't create a new one.
      final number = data['number'] as String?;
      final contactName = data['contactName'] as String?;
      await updateCallerInfo(callId, number: number, contactName: contactName);
      if (useLegacy) {
        await _sendNative(MessageTypes.callInfo, {
          'id': callId,
          'number': ?number,
          'contact_name': ?contactName,
        }, current);
      }
      return;
    }

    // ANSWERED / MISSED / ENDED: a state change for whichever call is
    // currently active, not a new call.
    final newStatus = switch (callState) {
      'ANSWERED' => 'answered',
      'MISSED' => 'missed',
      'ENDED' => 'ended',
      _ => null,
    };
    if (newStatus == null) return;

    final existingCall = _findCall(callId) ?? await _dao.getById(callId);
    if (current != null && !current()) return;
    // Don't override a status we already know locally -- e.g. we just
    // rejected this call ourselves, and the resulting RINGING->IDLE
    // transition would otherwise relabel it "missed".
    if (existingCall == null || existingCall.direction != 'incoming') return;
    if (existingCall.status == 'rejected') {
      if (callState != 'ANSWERED') _finishNativeCall(generation, callId);
      return;
    }

    // MISSED/ENDED can arrive with caller info the live broadcast never
    // resolved (see MirrorLineService.enrichFromCallLogThenNotify) --
    // CallEvent.copyWith only ever improves on what's already known, so
    // applying this unconditionally is safe even when it's empty/unchanged.
    final number = data['number'] as String?;
    final contactName = data['contactName'] as String?;
    if (number != null || contactName != null) {
      await updateCallerInfo(callId, number: number, contactName: contactName);
      if (useLegacy) {
        await _sendNative(MessageTypes.callInfo, {
          'id': callId,
          'number': ?number,
          'contact_name': ?contactName,
        }, current);
      }
    }

    await updateStatus(callId, newStatus);
    if (useLegacy) {
      await _sendNative(MessageTypes.callStatus, {
        'id': callId,
        'status': newStatus,
      }, current);
    }
    if (callState != 'ANSWERED') {
      _finishNativeCall(generation, callId);
    }
  }

  /// Records one ringing event without choosing a transport. Callers must
  /// route subsequent call transitions consistently with their chosen path.
  Future<CallEvent> recordNativeRinging(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? current,
  }) async {
    if ((data['state'] as String? ?? 'RINGING') != 'RINGING') {
      throw ArgumentError('Expected a ringing event');
    }
    final previous = _nativeEventQueue;
    final completed = Completer<void>();
    _nativeEventQueue = completed.future;
    try {
      if (previous != null) await previous;
      if (current != null && !current()) {
        throw StateError('Call route unavailable');
      }
      final event = await _recordNativeRinging(
        data,
        id: id,
        now: now,
        useLegacy: false,
        current: current,
      );
      if (current != null && !current()) {
        throw StateError('Call route unavailable');
      }
      return event;
    } finally {
      completed.complete();
    }
  }

  Future<CallEvent> _recordNativeRinging(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required bool useLegacy,
    bool Function()? current,
  }) async {
    final event = CallEvent(
      id: id,
      direction: 'incoming',
      number: (data['number'] as String?) ?? '',
      contactName: (data['contactName'] as String?) ?? '',
      timestamp: now,
      encrypted: '',
      status: 'ringing',
      createdAt: now,
    );
    final rawGeneration = data['callGeneration'];
    if (data.containsKey('callGeneration') &&
        (rawGeneration is! String ||
            !_nativeGenerationPattern.hasMatch(rawGeneration))) {
      throw ArgumentError('Invalid call generation');
    }
    final generation = rawGeneration as String?;
    if (generation != null && _nativeCalls.containsKey(generation)) {
      throw StateError('Call generation already recorded');
    }
    if (current == null) {
      await add(event);
    } else {
      await _dao.insertGuarded(event, current);
      if (!current() || !mounted) throw StateError('Call route unavailable');
      state = [...state, event];
    }
    _activeCallId = id;
    _activeCallUsesLegacy = useLegacy;
    _activeCallGeneration = generation;
    if (generation != null) {
      _nativeCalls[generation] = (
        id: id,
        legacy: useLegacy,
        createdAt: event.createdAt.millisecondsSinceEpoch,
      );
      while (_nativeCalls.length > 2) {
        _nativeCalls.remove(_nativeCalls.keys.first);
      }
    }
    return event;
  }

  Future<void> _handleCorrelatedNativeTransition(
    Map<dynamic, dynamic> data,
    String callState,
    String generation,
    bool Function()? routeCurrent,
  ) async {
    final association = _nativeCalls[generation];
    if (association == null) return;
    final status = switch (callState) {
      'RINGING_UPDATE' => null,
      'ANSWERED' => 'answered',
      'MISSED' => 'missed',
      'ENDED' => 'ended',
      _ => '',
    };
    if (status == '') return;
    final number = data['number'] as String?;
    final contactName = data['contactName'] as String?;
    bool current() =>
        mounted &&
        (routeCurrent?.call() ?? true) &&
        _nativeCalls[generation] == association;
    final updated = await _dao.updateCorrelatedNativeCall(
      id: association.id,
      createdAt: association.createdAt,
      associationCurrent: current,
      status: status,
      number: number,
      contactName: contactName,
    );
    if (!updated || !current()) return;
    state = state.map((event) {
      if (event.id != association.id) return event;
      return event.copyWith(
        status: status,
        number: number,
        contactName: contactName,
      );
    }).toList();
    if (status != null) _cancelWatchdog(association.id);
    if (association.legacy &&
        (callState == 'RINGING_UPDATE' ||
            number != null ||
            contactName != null)) {
      await _sendNative(MessageTypes.callInfo, {
        'id': association.id,
        'number': ?number,
        'contact_name': ?contactName,
      }, routeCurrent == null ? null : current);
    }
    if (status != null && association.legacy && current()) {
      await _sendNative(MessageTypes.callStatus, {
        'id': association.id,
        'status': status,
      }, routeCurrent == null ? null : current);
    }
    if (status != null && callState != 'ANSWERED' && current()) {
      _finishNativeCall(generation, association.id);
    }
  }

  Future<bool> _sendNative(
    String type,
    Map<String, dynamic> payload,
    bool Function()? current,
  ) {
    if (current == null) return _sendOrQueue(type, payload);
    if (!current()) return Future.value(false);
    final guarded = _guardedSendOrQueue;
    if (guarded == null) return Future.value(false);
    return guarded(type, payload, current);
  }

  void _forgetNativeCalls(Set<String> ids) {
    _nativeCalls.removeWhere((_, entry) => ids.contains(entry.id));
    if (ids.contains(_activeCallId)) {
      _activeCallId = null;
      _activeCallGeneration = null;
    }
  }

  void _finishNativeCall(String? generation, String callId) {
    if (generation != null) _nativeCalls.remove(generation);
    if (_activeCallId == callId) {
      _activeCallId = null;
      _activeCallGeneration = null;
    }
  }

  // -----------------------------------------------------------------------
  // Incoming peer messages (either device)
  // -----------------------------------------------------------------------

  Future<void> handleVerifiedEvent(
    String type,
    Map<String, dynamic> payload,
    String messageId,
    String encryptedPayload,
    DateTime receivedAt,
  ) => handleIncomingMessage(
    type,
    payload,
    MirrorMessage(
      type: type,
      id: messageId,
      payload: encryptedPayload,
      timestamp: receivedAt.millisecondsSinceEpoch,
    ),
    receivedAt,
  );

  Future<void> handleIncomingMessage(
    String type,
    Map<String, dynamic> payload,
    MirrorMessage message,
    DateTime now,
  ) async {
    switch (type) {
      case MessageTypes.callIncoming:
        final number = payload['number'] as String? ?? '';
        var contactName = payload['contact_name'] as String? ?? '';
        final id = payload['id'] as String? ?? message.id;
        // The Source device's address book may not have this contact even
        // if this (Main) device's does -- try locally before giving up on
        // a name and showing the bare number.
        if (contactName.isEmpty) {
          contactName = await TelephonyChannel.resolveContactName(number) ?? '';
        }
        final event = CallEvent(
          id: id,
          direction: 'incoming',
          number: number,
          contactName: contactName,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            payload['timestamp'] as int? ?? now.millisecondsSinceEpoch,
          ),
          encrypted: message.payload,
          status: 'ringing',
          createdAt: now,
        );
        await add(event);
        // A `call_status` peer message may have arrived before this
        // `call_incoming` (re-entrancy on the Source side, or queue
        // reorder). If so, it was buffered in `_pendingCallStatuses` --
        // apply it now so the call doesn't stay on "ringing".
        final pendingStatus = _pendingCallStatuses.remove(id);
        if (pendingStatus != null) {
          await updateStatus(id, pendingStatus);
        }
        // Render the notification from the *current* state (which may now
        // be `missed` after the buffered status above) instead of the
        // immutable local `event` (still `ringing`), so the body shows the
        // live status, not a stale "Çalıyor".
        final current = _findCall(id) ?? event;
        await _notifyCall(current);
        // Arm the self-healing watchdog: if the Source's MISSED never
        // arrives (socket died, queue lost) and the call is still
        // `ringing` after the timeout, it'll be auto-converted to `missed`
        // locally. Cancelled by updateStatus/remove* on any terminal
        // transition, so already-decided calls aren't touched.
        if (current.status == 'ringing') _armWatchdog(id);
        break;

      case MessageTypes.callRejected:
        final id = payload['id'] as String?;
        // Only actually end the call if it's still the one ringing --
        // guards against a reject command arriving after the call was
        // already answered/missed/ended, which would otherwise hang up
        // an unrelated live call instead of rejecting a ringing one.
        if (_isSource() && id != null && id == _activeCallId) {
          await TelephonyChannel.rejectCall();
          _finishNativeCall(_activeCallGeneration, id);
        }
        if (id != null) {
          await updateStatus(id, 'rejected');
        }
        break;

      case MessageTypes.callStatus:
        final id = payload['id'] as String?;
        final status = payload['status'] as String? ?? 'ended';
        if (id == null) break;
        final existing = _findCall(id);
        if (existing == null) {
          // The matching `call_incoming` hasn't been processed yet
          // (out-of-order delivery). Remember the status and apply it
          // once the call is created, so it doesn't stay on "ringing".
          _pendingCallStatuses[id] = status;
          break;
        }
        // Don't downgrade a terminal status the user already set: a
        // user-initiated reject on Main shouldn't be relabeled "missed"
        // when the Source's later IDLE/MISSED transition arrives.
        if (existing.status == 'rejected' && status != 'rejected') break;
        await updateStatus(id, status);
        // Update the existing call notification in place (same id) so it
        // reflects the live status (Cevaplandı/Cevapsız/Sonlandı) instead
        // of just sitting there saying "Çalıyor" forever.
        final updated = _findCall(id);
        if (updated != null) await _notifyCall(updated);
        break;

      case MessageTypes.callInfo:
        final id = payload['id'] as String?;
        if (id == null) break;
        await updateCallerInfo(
          id,
          number: payload['number'] as String?,
          contactName: payload['contact_name'] as String?,
        );
        final enriched = _findCall(id);
        if (enriched != null) await _notifyCall(enriched);
        break;

      default:
        _logger.i('CallFacade: unhandled message type $type');
    }
  }

  CallEvent? _findCall(String id) => state.where((e) => e.id == id).firstOrNull;

  /// Renders (or replaces, by id) the call notification from [event]'s
  /// current state. Single source of truth for notification rendering --
  /// callers always pass the *post-update* event so the body reflects the
  /// live status (missed/answered/ended) instead of a stale snapshot.
  Future<void> _notifyCall(CallEvent event) async {
    final l = appL10n(_ref);
    await _notify(
      id: int.tryParse(event.id) ?? 1,
      title: event.displayName(l),
      body: event.statusLabel(l),
      payload: NotificationPayload(type: 'call', id: event.id),
    );
  }

  // -----------------------------------------------------------------------
  // Watchdog (Main side only) -- self-healing for stuck "ringing" calls
  // -----------------------------------------------------------------------

  /// Arms a one-shot watchdog for a newly created `ringing` call. If the
  /// Source's MISSED `call_status` never arrives within the timeout, the
  /// call is locally converted to `missed` and its notification re-rendered
  /// so it doesn't sit on "Çalıyor" forever. Cancelled on every terminal
  /// transition via [_cancelWatchdog].
  void _armWatchdog(String id) {
    _cancelWatchdog(id);
    _ringingWatchdogs[id] = Timer(_ringingWatchdogTimeout, () async {
      _ringingWatchdogs.remove(id);
      final current = _findCall(id);
      if (current == null || current.status != 'ringing') return;
      await updateStatus(id, 'missed');
      final missed = _findCall(id);
      if (missed != null) await _notifyCall(missed);
    });
  }

  /// Cancels the watchdog for [id] if one is armed, and discards it. Called
  /// on every terminal transition (updateStatus, remove, removeMany,
  /// removeAll) so already-decided calls are never touched.
  void _cancelWatchdog(String id) {
    final timer = _ringingWatchdogs.remove(id);
    timer?.cancel();
  }

  void _cancelAllWatchdogs() {
    for (final timer in _ringingWatchdogs.values) {
      timer.cancel();
    }
    _ringingWatchdogs.clear();
  }

  // -----------------------------------------------------------------------
  // Outgoing (with offline queue, via the injected sendOrQueue)
  // -----------------------------------------------------------------------

  Future<bool> sendCallNotification(
    String number, {
    String? id,
    String? contactName,
  }) {
    final callId = id ?? const Uuid().v4();
    return _sendOrQueue(MessageTypes.callIncoming, {
      'id': callId,
      'number': number,
      if (contactName != null && contactName.isNotEmpty)
        'contact_name': contactName,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<bool> sendCallRejected(String callId) {
    return _sendOrQueue(MessageTypes.callRejected, {
      'id': callId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  void dispose() {
    _nativeCalls.clear();
    _activeCallId = null;
    _activeCallGeneration = null;
    _cancelAllWatchdogs();
    super.dispose();
  }
}
