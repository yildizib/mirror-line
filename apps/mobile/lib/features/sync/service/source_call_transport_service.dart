import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';
import 'package:mirrorline/features/sync/facade/source_call_transport_facade.dart';

final sourceCallTransportServiceProvider = Provider<SourceCallTransportService>(
  (ref) {
    final service = SourceCallTransportService(
      ref.read(sourceCallTransportFacadeProvider),
    );
    ref.onDispose(service.dispose);
    return service;
  },
);

/// Unwired call preference. A missing value leaves the existing legacy guard
/// to the eventual caller; it does not grant legacy, server, or call consent.
class SourceCallTransportService {
  SourceCallTransportService(this._facade) {
    _sessionSubscription = _facade.sessionChanges.listen((_) {
      _generation++;
      SourceCallTransportFacade.invalidateSharedRevision();
    });
  }

  final SourceCallTransportFacade _facade;
  late final StreamSubscription<void> _sessionSubscription;
  final _selectionChanges = StreamController<void>.broadcast(sync: true);
  bool _changing = false;
  bool _disposed = false;
  int _generation = 0;

  int get generation => SourceCallTransportFacade.sharedRevision;
  bool get isChanging => _changing;
  bool current(int generation) =>
      !_disposed &&
      !_changing &&
      !SourceCallTransportFacade.hasPendingWrite &&
      generation == SourceCallTransportFacade.sharedRevision;
  Stream<void> get selectionChanges => _selectionChanges.stream;
  Stream<void> get sessionChanges => _facade.sessionChanges;

  Future<SourceCallTransport?> read() async {
    final generation = this.generation;
    if (!current(generation)) throw StateError('Call selection unavailable');
    final value = await _facade.read(current: () => current(generation));
    if (!current(generation)) throw StateError('Call selection unavailable');
    return value;
  }

  /// Local-only route read; no preference value itself grants a transport.
  Future<SourceCallTransport?> readLocal() async {
    final generation = this.generation;
    if (!current(generation)) throw StateError('Call selection unavailable');
    final value = await _facade.readLocal(current: () => current(generation));
    if (!current(generation)) throw StateError('Call selection unavailable');
    return value;
  }

  Future<void> select(SourceCallTransport value) async {
    if (_disposed || _changing) throw StateError('Call selection unavailable');
    final generation = ++_generation;
    _changing = true;
    bool selectionCurrent() => !_disposed && _generation == generation;
    try {
      final pending = _facade.select(value, current: selectionCurrent);
      _selectionChanges.add(null);
      await pending;
      if (!selectionCurrent()) throw StateError('Call selection unavailable');
    } finally {
      _changing = false;
      if (!_disposed) _selectionChanges.add(null);
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    SourceCallTransportFacade.invalidateSharedRevision();
    unawaited(_sessionSubscription.cancel());
    unawaited(_selectionChanges.close());
  }
}
