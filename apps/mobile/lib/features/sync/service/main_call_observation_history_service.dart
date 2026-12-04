import 'package:mirrorline/features/sync/facade/main_call_observation_history_facade.dart';

class CallObservationView {
  const CallObservationView({
    required this.senderDeviceId,
    required this.callId,
    required this.number,
    required this.contactName,
    required this.observedAt,
  });
  final String senderDeviceId, callId, number, contactName;
  final int observedAt;
}

class CallObservationPageCursor {
  const CallObservationPageCursor._(this._value);
  final MainCallObservationCursor _value;
}

class CallObservationPage {
  const CallObservationPage(this.items, this.next);
  final List<CallObservationView> items;
  final CallObservationPageCursor? next;
}

class MainCallObservationHistoryService {
  MainCallObservationHistoryService(this._facade);
  final MainCallObservationHistoryFacade _facade;

  /// Captures the authenticated current Main without exposing owner IDs.
  Future<MainCallObservationHistory?> captureCurrent() async {
    final reader = await _facade.captureCurrent();
    return reader == null ? null : MainCallObservationHistory._(reader);
  }

  Future<MainCallObservationHistory?> capture({
    required String userId,
    required String deviceId,
  }) async {
    final reader = await _facade.capture(userId: userId, deviceId: deviceId);
    return reader == null ? null : MainCallObservationHistory._(reader);
  }
}

class MainCallObservationHistory {
  MainCallObservationHistory._(this._reader);
  final MainCallObservationReader _reader;
  Future<CallObservationPage> read({
    int limit = 50,
    CallObservationPageCursor? before,
  }) async {
    final page = await _reader.read(limit: limit, before: before?._value);
    return CallObservationPage(
      List.unmodifiable(
        page.items.map(
          (e) => CallObservationView(
            senderDeviceId: e.senderDeviceId,
            callId: e.event.callId,
            number: e.event.number,
            contactName: e.event.contactName,
            observedAt: e.event.observedAt,
          ),
        ),
      ),
      page.next == null ? null : CallObservationPageCursor._(page.next!),
    );
  }
}
