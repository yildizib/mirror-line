// ignore_for_file: prefer_initializing_formals

import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';

/// Explicit server-only path. Local recording can succeed even when enqueue
/// fails; no other transport is selected. This service schedules no retries.
final class SourceSmsObservationService {
  SourceSmsObservationService({
    required SmsFacade sms,
    required SourceObservationOutboxService outbox,
  }) : _sms = sms,
       _outbox = outbox;

  final SmsFacade _sms;
  final SourceObservationOutboxService _outbox;

  /// Returns the queued envelope ID; server acceptance requires [retry].
  Future<String> recordAndEnqueue(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
  }) async {
    final message = await _sms.recordNativeEvent(data, id: id, now: now);
    final timestamp = message.timestamp.millisecondsSinceEpoch;
    return _outbox.enqueueSms(
      RelaySmsIncomingPayload(
        id: message.id,
        address: message.address,
        contactName: message.contactName,
        body: message.body,
        threadId: message.threadId,
        timestamp: timestamp,
        notAfter: timestamp + RelaySmsIncomingPayload.maxValidityMs,
      ),
      lease,
    );
  }

  /// True means the targeted POST was accepted, not delivered to Main.
  Future<bool> retry(String messageId) => _outbox.retry(messageId);
}
