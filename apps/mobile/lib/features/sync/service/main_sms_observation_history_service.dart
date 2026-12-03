import 'package:mirrorline/features/sync/facade/main_sms_observation_history_facade.dart';

class SmsObservationView {
  const SmsObservationView({
    required this.senderDeviceId,
    required this.id,
    required this.address,
    required this.body,
    required this.threadId,
    required this.contactName,
    required this.observedAt,
    this.sourceLabel,
  });
  final String senderDeviceId, id, address, body, threadId, contactName;
  final int observedAt;
  final String? sourceLabel;
}

class SmsObservationPageCursor {
  const SmsObservationPageCursor._(this._value);
  final MainSmsObservationCursor _value;
}

class SmsObservationPage {
  const SmsObservationPage(this.items, this.next);
  final List<SmsObservationView> items;
  final SmsObservationPageCursor? next;
}

class MainSmsObservationHistoryService {
  MainSmsObservationHistoryService(this._facade);
  final MainSmsObservationHistoryFacade _facade;

  /// Captures the authenticated current Main without exposing owner IDs.
  Future<MainSmsObservationHistory?> captureCurrent() async {
    final reader = await _facade.captureCurrent();
    return reader == null ? null : MainSmsObservationHistory._(reader);
  }

  Future<MainSmsObservationHistory?> capture({
    required String userId,
    required String deviceId,
  }) async {
    final reader = await _facade.capture(userId: userId, deviceId: deviceId);
    return reader == null ? null : MainSmsObservationHistory._(reader);
  }
}

class MainSmsObservationHistory {
  MainSmsObservationHistory._(this._reader);
  final MainSmsObservationReader _reader;
  Future<SmsObservationPage> read({
    int limit = 50,
    SmsObservationPageCursor? before,
  }) async {
    final page = await _reader.read(limit: limit, before: before?._value);
    return SmsObservationPage(
      List.unmodifiable(
        page.items.map(
          (e) => SmsObservationView(
            senderDeviceId: e.senderDeviceId,
            id: e.event.id,
            address: e.event.address,
            body: e.event.body,
            threadId: e.event.threadId,
            contactName: e.event.contactName,
            observedAt: e.event.timestamp,
            sourceLabel: e.sourceLabel,
          ),
        ),
      ),
      page.next == null ? null : SmsObservationPageCursor._(page.next!),
    );
  }
}
