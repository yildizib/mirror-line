import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/source_sms_transport_facade.dart';

/// Unwired preference service. Consent and dispatch remain separate.
final sourceSmsTransportServiceProvider = Provider<SourceSmsTransportService>(
  (ref) =>
      SourceSmsTransportService(ref.read(sourceSmsTransportFacadeProvider)),
);

class SourceSmsTransportService {
  SourceSmsTransportService(this._facade);
  final SourceSmsTransportFacade _facade;

  /// Signals local session mutation, never remote role or trust changes.
  Stream<void> get sessionChanges => _facade.sessionChanges;

  Future<SourceSmsTransport> read() => _facade.read();
  Future<void> select(SourceSmsTransport value) => _facade.select(value);
}
