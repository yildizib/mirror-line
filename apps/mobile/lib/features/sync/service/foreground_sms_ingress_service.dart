import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';

final foregroundSmsIngressServiceProvider =
    Provider<ForegroundSmsIngressService>((ref) {
      final service = ForegroundSmsIngressService(
        ref.read(nativeEventIngressFacadeProvider),
        ref.read(sourcePurposeConsentServiceProvider),
        ref.read(sourceSmsTransportServiceProvider),
      );
      ref.onDispose(service.dispose);
      return service;
    });

/// Owns only an ephemeral foreground registration, not delivery or retry.
class ForegroundSmsIngressService {
  ForegroundSmsIngressService(this._native, this._consent, this._selection) {
    _subscriptions = [
      _consent.changes.listen((_) => _invalidate()),
      _selection.selectionChanges.listen((_) => _invalidate()),
      _selection.sessionChanges.listen((_) => _invalidate()),
    ];
  }
  final NativeEventIngressFacade _native;
  final SourcePurposeConsentService _consent;
  final SourceSmsTransportService _selection;
  late final List<StreamSubscription<void>> _subscriptions;
  bool _foreground = false, _disposed = false;
  int _generation = 0;
  String? _epoch;
  String? _pendingStop;
  CapturedSourcePurposeLease? _lease;
  Future<void> _tail = Future.value();

  void foreground(bool value) {
    _foreground = value;
    _invalidate();
  }

  void _invalidate() {
    final generation = ++_generation;
    final old = _epoch;
    if (old != null) _pendingStop = old;
    _epoch = null;
    _lease = null;
    _tail = _tail
        .catchError((Object _) {})
        .then((_) async {
          final pendingStop = _pendingStop;
          if (pendingStop != null) {
            try {
              await _native.stopForegroundSms(pendingStop);
              if (_pendingStop == pendingStop) _pendingStop = null;
            } catch (_) {
              // Never start a new epoch until the old stop is confirmed.
              return;
            }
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
            if (!await _native.startForegroundSms(epoch)) return;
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
              try {
                await _native.stopForegroundSms(attemptedEpoch);
              } catch (_) {
                _pendingStop = attemptedEpoch;
              }
            }
          }
        })
        .catchError((Object _) {
          // A failed local fence must not poison future stop or retry attempts.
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
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }
}
