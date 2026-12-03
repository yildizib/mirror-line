import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/source_sms_transport_facade.dart';

/// Source SMS preference and local change fence. Consent remains separate.
final sourceSmsTransportServiceProvider = Provider<SourceSmsTransportService>((
  ref,
) {
  final service = SourceSmsTransportService(
    ref.read(sourceSmsTransportFacadeProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

class SourceSmsTransportService {
  SourceSmsTransportService(this._facade) {
    _sessionSubscription = _facade.sessionChanges.listen((_) => _generation++);
  }
  final SourceSmsTransportFacade _facade;
  late final StreamSubscription<void> _sessionSubscription;
  int _generation = 0;
  int get generation => _generation;
  bool current(int generation) => !_changing && _generation == generation;
  bool _changing = false;
  bool get isChanging => _changing;
  final _selectionChanges = StreamController<void>.broadcast(sync: true);
  Stream<void> get selectionChanges => _selectionChanges.stream;
  void dispose() {
    _generation++;
    _sessionSubscription.cancel();
    _selectionChanges.close();
  }

  /// Signals local session mutation, never remote role or trust changes.
  Stream<void> get sessionChanges => _facade.sessionChanges;

  Future<SourceSmsTransport?> read() => _facade.read();
  Future<void> select(SourceSmsTransport value) async {
    if (_changing) throw StateError('SMS selection already changing');
    _generation++;
    _changing = true;
    _selectionChanges.add(null);
    try {
      await _facade.select(value);
    } finally {
      _changing = false;
      _selectionChanges.add(null);
    }
  }
}
