// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/main_foreground_relay_composition.dart';
import 'package:mirrorline/features/sync/service/main_observation_policy_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_receive_service.dart';

final mainObservationForegroundClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final mainObservationForegroundServiceProvider =
    Provider<MainObservationForegroundService>((ref) {
      final account = ref.read(accountSessionFacadeProvider);
      final service = MainObservationForegroundService(
        changes: account.sessionChanges,
        run: (current) async {
          final run = Object();
          final provider = mainForegroundRelayProvider(run);
          final keepAlive = ref.listen(provider, (_, _) {});
          try {
            final composition = await ref.read(provider.future);
            if (!current() || composition == null) {
              throw StateError('Main unavailable');
            }
            final receiver = MainObservationReceiveService(
              relay: () async => composition.relay,
              policy: MainObservationPolicyService(
                account: account,
                keys: () async => composition.keys,
                clock: ref.read(mainObservationForegroundClockProvider),
              ),
            );
            return await receiver.checkNow(current: current);
          } finally {
            keepAlive.close();
          }
        },
      );
      ref.onDispose(service.dispose);
      return service;
    });

/// One bounded attempt per foreground transition; no polling or LAN fallback.
class MainObservationForegroundService {
  MainObservationForegroundService({
    required Future<MainObservationCheckResult> Function(bool Function()) run,
    required Stream<void> changes,
  }) : _run = run {
    _subscription = changes.listen((_) {
      _generation++;
    });
  }
  final Future<MainObservationCheckResult> Function(bool Function()) _run;
  late final StreamSubscription<void> _subscription;
  bool _foreground = false,
      _disposed = false,
      _running = false,
      _pending = false;
  int _generation = 0;
  MainObservationCheckResult? lastResult;
  bool failed = false;

  void foreground(bool value) {
    if (_disposed || _foreground == value) return;
    _foreground = value;
    _generation++;
    if (!value) {
      _pending = false;
      return;
    }
    if (_running) {
      _pending = true;
      return;
    }
    unawaited(_start());
  }

  Future<void> _start() async {
    if (_disposed || !_foreground || _running) return;
    _running = true;
    _pending = false;
    final generation = _generation;
    bool current() => !_disposed && _foreground && generation == _generation;
    try {
      final result = await _run(current);
      if (current()) {
        lastResult = result;
        failed = false;
      }
    } catch (_) {
      if (current()) {
        lastResult = null;
        failed = true;
      }
    } finally {
      _running = false;
      if (!_disposed && _foreground && _pending) unawaited(_start());
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _pending = false;
    unawaited(_subscription.cancel());
  }
}
