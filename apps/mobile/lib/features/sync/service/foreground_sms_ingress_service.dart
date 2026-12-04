import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';

// Native facade start/stop calls are stateless channel operations. Keep the
// first facade and pending token across ProviderContainers in this isolate.
// A new Dart engine is a separate lifecycle and cannot recover this memory.
ForegroundSmsNativeCoordinator? _engineCoordinator;

final foregroundSmsIngressServiceProvider =
    Provider<ForegroundSmsIngressService>((ref) {
      final native = ref.read(nativeEventIngressFacadeProvider);
      final service = ForegroundSmsIngressService(
        native,
        ref.read(sourcePurposeConsentServiceProvider),
        ref.read(sourceSmsTransportServiceProvider),
        coordinator: _engineCoordinator ??= ForegroundSmsNativeCoordinator(
          native,
        ),
      );
      ref.onDispose(service.dispose);
      return service;
    });

/// Serializes exact-token operations for one engine-scoped native facade.
enum ForegroundSmsClearResult { ready, activeOwner, stopFailed }

class ForegroundSmsNativeCoordinator {
  ForegroundSmsNativeCoordinator(this._native);
  final NativeEventIngressFacade _native;
  String? _pending;
  Object? _owner;
  bool _retired = false;
  final _waiters = <Object, void Function()>{};
  Future<void> _tail = Future.value();

  void run(Future<void> Function() operation) {
    _tail = _tail
        .catchError((Object _) {})
        .then((_) => operation())
        .catchError((Object _) {});
  }

  Future<ForegroundSmsClearResult> clearPending() async {
    final token = _pending;
    if (token == null) return ForegroundSmsClearResult.ready;
    if (!_retired) return ForegroundSmsClearResult.activeOwner;
    try {
      await _native.stopForegroundSms(token);
      if (_pending == token) {
        _pending = null;
        _owner = null;
        _retired = false;
      }
      return ForegroundSmsClearResult.ready;
    } catch (_) {
      return ForegroundSmsClearResult.stopFailed;
    }
  }

  Future<bool> start(String token, Object owner) async {
    _owner = owner;
    _retired = false;
    _pending = token; // A lost response may still have started native ingress.
    return _native.startForegroundSms(token);
  }

  void retire(Object owner) {
    if (identical(_owner, owner)) {
      _retired = true;
      final callbacks = _waiters.values.toList();
      _waiters.clear();
      for (final callback in callbacks) {
        scheduleMicrotask(callback);
      }
    }
  }

  void waitForRetirement(Object owner, void Function() callback) {
    if (_owner == null || _retired) {
      scheduleMicrotask(callback);
    } else if (!identical(_owner, owner)) {
      _waiters[owner] = callback;
    }
  }

  void cancelWait(Object owner) => _waiters.remove(owner);

  Future<void> stopExact(String token, Object owner) async {
    if (_pending == token && identical(_owner, owner)) {
      _retired = true;
      await clearPending();
    }
  }
}

final _coordinators = Expando<ForegroundSmsNativeCoordinator>();

/// Owns only an ephemeral foreground registration, not delivery or retry.
class ForegroundSmsIngressService {
  ForegroundSmsIngressService(
    NativeEventIngressFacade native,
    this._consent,
    this._selection, {
    ForegroundSmsNativeCoordinator? coordinator,
  }) : _coordinator =
           coordinator ??
           (_coordinators[native] ??= ForegroundSmsNativeCoordinator(native)) {
    _subscriptions = [
      _consent.changes.listen((_) => _invalidate()),
      _selection.selectionChanges.listen((_) => _invalidate()),
      _selection.sessionChanges.listen((_) => _invalidate()),
    ];
  }
  final SourcePurposeConsentService _consent;
  final SourceSmsTransportService _selection;
  final ForegroundSmsNativeCoordinator _coordinator;
  final Object _owner = Object();
  late final List<StreamSubscription<void>> _subscriptions;
  bool _foreground = false, _disposed = false;
  int _generation = 0;
  String? _epoch;
  CapturedSourcePurposeLease? _lease;
  bool _preRecordUnavailable = false;
  bool _outcomeUnconfirmed = false;
  final _outcomeChanges = StreamController<bool>.broadcast(sync: true);
  final _statusChanges = StreamController<bool>.broadcast(sync: true);

  bool get preRecordUnavailable => _preRecordUnavailable;
  Stream<bool> get statusChanges => _statusChanges.stream;
  bool get outcomeUnconfirmed => _outcomeUnconfirmed;
  Stream<bool> get outcomeChanges => _outcomeChanges.stream;

  void reportOutcomeUnconfirmed(
    String epoch,
    CapturedSourcePurposeLease lease,
  ) {
    if (!eventCurrent(epoch, lease) || _outcomeUnconfirmed) return;
    _outcomeUnconfirmed = true;
    _outcomeChanges.add(true);
  }

  void reportPreRecordUnavailable(
    String epoch,
    CapturedSourcePurposeLease lease,
  ) {
    if (!eventCurrent(epoch, lease) || _preRecordUnavailable) return;
    _preRecordUnavailable = true;
    _statusChanges.add(true);
  }

  void foreground(bool value) {
    _foreground = value;
    _invalidate();
  }

  void _invalidate() {
    final generation = ++_generation;
    if (_preRecordUnavailable) {
      _preRecordUnavailable = false;
      _statusChanges.add(false);
    }
    if (_outcomeUnconfirmed) {
      _outcomeUnconfirmed = false;
      _outcomeChanges.add(false);
    }
    _coordinator.cancelWait(_owner);
    _epoch = null;
    _lease = null;
    _coordinator.retire(_owner);
    _coordinator.run(() async {
      final result = await _coordinator.clearPending();
      if (result != ForegroundSmsClearResult.ready) {
        if (result == ForegroundSmsClearResult.activeOwner &&
            !_disposed &&
            _foreground &&
            generation == _generation) {
          _coordinator.waitForRetirement(_owner, () {
            if (!_disposed && _foreground && generation == _generation) {
              _invalidate();
            }
          });
        }
        return;
      }
      if (_disposed ||
          !_foreground ||
          _selection.isChanging ||
          generation != _generation) {
        return;
      }
      final lease = _consent.capture(SourcePurpose.smsObservation);
      if (lease == null) return;
      String? attemptedEpoch;
      var committed = false;
      try {
        if (await _selection.read() != SourceSmsTransport.server ||
            !await _consent.capturedCurrent(
              lease,
              purpose: lease.purpose,
              user: lease.user,
              source: lease.source,
              main: lease.main,
            ) ||
            _disposed ||
            !_foreground ||
            generation != _generation) {
          return;
        }
        final epoch = const Uuid().v4();
        attemptedEpoch = epoch;
        if (!await _coordinator.start(epoch, _owner)) return;
        if (await _selection.read() != SourceSmsTransport.server ||
            !await _consent.capturedCurrent(
              lease,
              purpose: lease.purpose,
              user: lease.user,
              source: lease.source,
              main: lease.main,
            ) ||
            _disposed ||
            !_foreground ||
            _selection.isChanging ||
            generation != _generation ||
            !_consent.capturedInMemoryCurrent(lease)) {
          return;
        }
        _epoch = epoch;
        _lease = lease;
        committed = true;
      } catch (_) {
        // Selection, permission or platform failures never authorize ingress.
      } finally {
        if (!committed && attemptedEpoch != null) {
          await _coordinator.stopExact(attemptedEpoch, _owner);
        }
      }
    });
  }

  CapturedSourcePurposeLease? leaseForEvent(Object? epoch) {
    final lease = _lease;
    if (_disposed ||
        !_foreground ||
        epoch is! String ||
        epoch != _epoch ||
        lease == null ||
        _selection.isChanging ||
        !_consent.capturedInMemoryCurrent(lease)) {
      return null;
    }
    return lease;
  }

  bool eventCurrent(String epoch, CapturedSourcePurposeLease lease) =>
      identical(leaseForEvent(epoch), lease);

  void dispose() {
    _disposed = true;
    _invalidate();
    _statusChanges.close();
    _outcomeChanges.close();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }
}
