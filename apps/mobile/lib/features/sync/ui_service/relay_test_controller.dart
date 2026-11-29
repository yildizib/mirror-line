import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/relay_test_facade.dart';

final relayTestControllerProvider =
    FutureProvider.autoDispose<RelayTestController?>((ref) async {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      final account = ref.watch(accountSessionFacadeProvider);
      final keysFuture = ref.watch(keyLifecycleFacadeProvider.future);
      final relayFuture = ref.watch(encryptedRelayFacadeProvider.future);
      final keys = await keysFuture;
      final relay = await relayFuture;
      if (disposed || keys == null || relay == null) return null;
      final facade = await RelayTestFacade.create(account, keys, relay);
      if (facade == null || !await facade.sessionCurrent() || disposed) {
        return null;
      }
      final controller = RelayTestController(facade);
      ref.onDispose(controller.dispose);
      await controller.refresh();
      return disposed ? null : controller;
    });

/// One instance belongs to one visible route. Consent is never persisted.
enum RelayTestStatus { sent, retried, checked }

enum RelayTestError {
  unavailable,
  sessionExpired,
  countsUnavailable,
  keyOrPeerBlocked,
}

class RelayTestController extends ChangeNotifier {
  RelayTestController(this._facade);
  final RelayTestFacade _facade;
  List<RelayTestPeer> _peers = const [];
  String? _selectedPeerId;
  bool _consent = false;
  bool _busy = false;
  bool _disposed = false;
  int _generation = 0;
  bool _countsPending = false;
  bool _countsAvailable = false;
  RelayTestCounts _counts = (queued: 0, accepted: 0, received: 0, uncertain: 0);
  RelayTestStatus? _status;
  RelayTestError? _error;

  List<RelayTestPeer> get peers => _peers;
  String? get selectedPeerId => _selectedPeerId;
  bool get consent => _consent;
  bool get busy => _busy;
  RelayTestCounts get counts => _counts;
  bool get countsAvailable => _countsAvailable;
  RelayTestStatus? get status => _status;
  RelayTestError? get error => _error;

  Future<void> selectPeer(String? id) async {
    if (_disposed || id == _selectedPeerId) return;
    if (id != null && !_peers.any((peer) => peer.deviceId == id)) return;
    _generation++;
    _selectedPeerId = id;
    _consent = false;
    _counts = (queued: 0, accepted: 0, received: 0, uncertain: 0);
    _countsAvailable = false;
    _countsPending = id != null;
    _status = null;
    _error = null;
    notifyListeners();
    if (!_busy && _countsPending) await refreshCounts();
  }

  void setConsent(bool value) {
    if (_disposed || (value && _selectedPeerId == null) || value == _consent) {
      return;
    }
    _generation++;
    _consent = value;
    if (!value && _busy) _countsAvailable = false;
    _status = null;
    _error = null;
    notifyListeners();
  }

  Future<void> refresh() => _run((generation, _) async {
    try {
      final peers = await _facade.peers();
      if (!await _sessionGuard(generation)) return;
      _peers = peers;
      if (!_peers.any((peer) => peer.deviceId == _selectedPeerId)) {
        _selectedPeerId = null;
        _consent = false;
        _countsAvailable = false;
        _counts = (queued: 0, accepted: 0, received: 0, uncertain: 0);
      } else {
        _countsAvailable = false;
        try {
          final counts = await _facade.counts(_selectedPeerId!);
          if (!await _sessionGuard(generation)) return;
          _counts = counts;
          _countsAvailable = true;
        } catch (_) {
          if (await _sessionGuard(generation)) {
            _error = RelayTestError.countsUnavailable;
          }
        }
      }
    } catch (error) {
      if (await _sessionGuard(generation)) {
        _clearChoices();
        _error = _classify(error);
      }
    }
  }, requiresConsent: false);

  Future<void> sendTest() => _run((generation, peer) async {
    Future<bool> guard() => _guard(generation, peer!);
    await _facade.enqueue(peer!, guard);
    if (!await guard()) return;
    await _facade.flush(peer, guard);
    if (!await guard()) return;
    final counts = await _facade.counts(peer);
    if (!await guard()) return;
    _counts = counts;
    _countsAvailable = true;
    _status = RelayTestStatus.sent;
  });

  Future<void> retry() => _run((generation, peer) async {
    Future<bool> guard() => _guard(generation, peer!);
    await _facade.flush(peer!, guard);
    if (!await guard()) return;
    final counts = await _facade.counts(peer);
    if (!await guard()) return;
    _counts = counts;
    _countsAvailable = true;
    _status = RelayTestStatus.retried;
  });

  Future<void> checkNow() => _run((generation, peer) async {
    Future<bool> guard() => _guard(generation, peer!);
    await _facade.pull(peer!, guard);
    if (!await guard()) return;
    final counts = await _facade.counts(peer);
    if (!await guard()) return;
    _counts = counts;
    _countsAvailable = true;
    _status = RelayTestStatus.checked;
  });

  bool _current(int generation) => !_disposed && generation == _generation;

  void _clearChoices() {
    _generation++;
    _peers = const [];
    _selectedPeerId = null;
    _consent = false;
    _countsPending = false;
    _countsAvailable = false;
    _counts = (queued: 0, accepted: 0, received: 0, uncertain: 0);
    _status = null;
  }

  Future<bool> _sessionGuard(int generation) async {
    if (_disposed) return false;
    final current = await _facade.sessionCurrent();
    if (!current && !_disposed) {
      _clearChoices();
      _error = RelayTestError.sessionExpired;
      notifyListeners();
    }
    return current && _current(generation);
  }

  Future<bool> _guard(int generation, String peer) async {
    if (!_current(generation) || !_consent || _selectedPeerId != peer) {
      return false;
    }
    return await _sessionGuard(generation) &&
        _consent &&
        _selectedPeerId == peer;
  }

  /// Reads durable local counters without enabling consent or retrying a send.
  Future<void> refreshCounts() => _run((generation, peer) async {
    if (peer == null) return;
    _countsPending = false;
    try {
      final counts = await _facade.counts(peer);
      if (!await _sessionGuard(generation)) return;
      _counts = counts;
      _countsAvailable = true;
    } catch (_) {
      if (await _sessionGuard(generation)) {
        _countsAvailable = false;
        _error = RelayTestError.countsUnavailable;
      }
    }
  }, requiresConsent: false);

  RelayTestError _classify(Object error) =>
      RelayTestFacade.isKeyOrPeerBlocked(error)
      ? RelayTestError.keyOrPeerBlocked
      : RelayTestError.unavailable;

  Future<void> _run(
    Future<void> Function(int generation, String? peer) operation, {
    bool requiresConsent = true,
  }) async {
    if (_disposed ||
        _busy ||
        (requiresConsent && (!_consent || _selectedPeerId == null))) {
      return;
    }
    final generation = _generation;
    final peer = _selectedPeerId;
    _busy = true;
    _error = null;
    _status = null;
    notifyListeners();
    try {
      if (requiresConsent
          ? await _guard(generation, peer!)
          : await _sessionGuard(generation)) {
        await operation(generation, peer);
      }
    } catch (error) {
      if (await _sessionGuard(generation)) {
        _error = _classify(error);
        if (peer != null) {
          try {
            final counts = await _facade.counts(peer);
            if (await _sessionGuard(generation)) {
              _counts = counts;
              _countsAvailable = true;
            }
          } catch (_) {
            if (await _sessionGuard(generation)) {
              _countsAvailable = false;
              if (_error == RelayTestError.unavailable) {
                _error = RelayTestError.countsUnavailable;
              }
            }
          }
        }
      }
    } finally {
      if (!_disposed) await _sessionGuard(_generation);
      _busy = false;
      if (!_disposed) notifyListeners();
      if (!_disposed && _countsPending) unawaited(refreshCounts());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _consent = false;
    _generation++;
    super.dispose();
  }
}
