import 'dart:convert';

import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/source_sms_capture_dao.dart';
import 'package:mirrorline/features/sync/domain/source_sms_capture_policy.dart';

/// Typed local capture only; it grants no relay or retry authority.
class SourceSmsCaptureFacade {
  SourceSmsCaptureFacade(this._dao);
  final SourceSmsCaptureDao _dao;

  Future<SourceSmsCaptureResult> capture({
    required String user,
    required String source,
    required String eventId,
    required RelaySmsIncomingPayload payload,
    required bool Function() current,
  }) {
    if (payload.id != eventId) throw ArgumentError('Capture identity mismatch');
    return _dao.put(
      user: user,
      source: source,
      event: eventId,
      observedAt: payload.timestamp,
      payload: utf8.decode(payload.encode()),
      current: current,
    );
  }

  Future<List<RelaySmsIncomingPayload>> read({
    required String user,
    required String source,
    required int limit,
    required bool Function() current,
  }) async {
    final records = await _dao.read(
      user: user,
      source: source,
      limit: limit,
      current: current,
    );
    final values = records
        .map((record) => RelaySmsIncomingPayload.decode(utf8.encode(record)))
        .toList(growable: false);
    if (!current()) throw StateError('Capture scope changed');
    return List.unmodifiable(values);
  }
}
