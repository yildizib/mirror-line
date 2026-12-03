import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/service/source_observation_lease_guard.dart';

/// Unwired per-instance authorization registry. Restart loses all retry grants;
/// orphaned rows must never be attached to a newly granted lease.
final class SourceObservationOutboxService {
  SourceObservationOutboxService({
    required EncryptedRelayFacade relay,
    required SourcePurposeConsentService consent,
    DateTime Function()? clock,
    bool Function()? additionalCurrent,
  }) : // Keep the lower-layer dependencies private to the Service.
       // ignore: prefer_initializing_formals
       _relay = relay,
       // ignore: prefer_initializing_formals
       _consent = consent,
       _clock = clock ?? DateTime.now,
       // ignore: prefer_initializing_formals
       _additionalCurrent = additionalCurrent;
  final EncryptedRelayFacade _relay;
  final SourcePurposeConsentService _consent;
  final DateTime Function() _clock;
  final bool Function()? _additionalCurrent;
  final _entries =
      <
        String,
        ({String type, String peer, SourceObservationLeaseGuard guard})
      >{};

  Future<String> enqueueCall(
    RelayCallObservation event,
    CapturedSourcePurposeLease lease,
  ) => _enqueueSequencedCall(
    lease: lease,
    callId: event.callId,
    type: RelayCallObservation.messageType,
    notAfter: event.notAfter,
    payload: (sequence) => RelayCallObservation(
      callId: event.callId,
      number: event.number,
      contactName: event.contactName,
      observedAt: event.observedAt,
      notAfter: event.notAfter,
      sequence: sequence,
    ).encode(),
  );

  /// Assigns the next sequence atomically for this call scope.
  Future<String> enqueueCallStatus({
    required String callId,
    required String status,
    required int observedAt,
    required int notAfter,
    required CapturedSourcePurposeLease lease,
  }) => _enqueueSequencedCall(
    lease: lease,
    callId: callId,
    type: RelayCallStatus.messageType,
    notAfter: notAfter,
    payload: (sequence) => RelayCallStatus(
      callId: callId,
      sequence: sequence,
      status: status,
      observedAt: observedAt,
      notAfter: notAfter,
    ).encode(),
  );

  /// Assigns the next sequence atomically for this call scope.
  Future<String> enqueueCallInfo({
    required String callId,
    required String? number,
    required String? contactName,
    required int observedAt,
    required int notAfter,
    required CapturedSourcePurposeLease lease,
  }) => _enqueueSequencedCall(
    lease: lease,
    callId: callId,
    type: RelayCallInfo.messageType,
    notAfter: notAfter,
    payload: (sequence) => RelayCallInfo(
      callId: callId,
      sequence: sequence,
      number: number,
      contactName: contactName,
      observedAt: observedAt,
      notAfter: notAfter,
    ).encode(),
  );

  Future<String> _enqueueSequencedCall({
    required CapturedSourcePurposeLease lease,
    required String callId,
    required String type,
    required int notAfter,
    required List<int> Function(int) payload,
  }) async {
    if (lease.user != _relay.ownerUserId ||
        lease.source != _relay.ownerDeviceId ||
        lease.purpose != SourcePurpose.callObservation ||
        lease.main.isEmpty ||
        lease.main == lease.source) {
      throw StateError('Observation scope unavailable.');
    }
    final result = await _relay
        .enqueueSequencedCall<SourceObservationLeaseGuard>(
          peerDeviceId: lease.main,
          callId: callId,
          messageType: type,
          buildPayload: payload,
          newGuard: () => SourceObservationLeaseGuard(
            consent: _consent,
            lease: lease,
            notAfter: DateTime.fromMillisecondsSinceEpoch(
              notAfter,
              isUtc: true,
            ),
            clock: _clock,
            additionalCurrent: _additionalCurrent,
          ),
          authorization: (guard) => guard.authorize,
          admissionCurrent: (guard, id, messageType, peer) =>
              guard.admissionCurrent(
                messageId: id,
                messageType: messageType,
                peerDeviceId: peer,
              ),
        );
    _entries[result.messageId] = (
      type: type,
      peer: lease.main,
      guard: result.guard,
    );
    return result.messageId;
  }

  Future<String> enqueueSms(
    RelaySmsIncomingPayload event,
    CapturedSourcePurposeLease lease,
  ) => _enqueue(
    lease: lease,
    purpose: SourcePurpose.smsObservation,
    type: RelaySmsIncomingPayload.messageType,
    payload: event.encode(),
    notAfter: event.notAfter,
  );

  Future<String> _enqueue({
    required CapturedSourcePurposeLease lease,
    required SourcePurpose purpose,
    required String type,
    required List<int> payload,
    required int notAfter,
  }) async {
    if (lease.user != _relay.ownerUserId ||
        lease.source != _relay.ownerDeviceId ||
        lease.purpose != purpose ||
        lease.main.isEmpty ||
        lease.main == lease.source) {
      throw StateError('Observation scope unavailable.');
    }
    final guard = SourceObservationLeaseGuard(
      consent: _consent,
      lease: lease,
      notAfter: DateTime.fromMillisecondsSinceEpoch(notAfter, isUtc: true),
      clock: _clock,
      additionalCurrent: _additionalCurrent,
    );
    if (!await guard.authorize(messageType: type, peerDeviceId: lease.main)) {
      throw StateError('Observation lease unavailable.');
    }
    final id = await _relay.enqueue(
      peerDeviceId: lease.main,
      messageType: type,
      plaintext: payload,
      authorizeCallSms: guard.authorize,
      admissionCurrent: guard.admissionCurrent,
    );
    if (!await guard.authorize(
      messageType: type,
      peerDeviceId: lease.main,
      messageId: id,
    )) {
      throw StateError('Observation lease unavailable.');
    }
    _entries[id] = (type: type, peer: lease.main, guard: guard);
    return id;
  }

  /// Only a row admitted by this instance can be retried. Failure retains its
  /// original guard; successful delivery or absent row removes the entry.
  Future<bool> retry(String messageId) async {
    final entry = _entries[messageId];
    if (entry == null) return false;
    final sent = await _relay.flushObservation(
      messageId: messageId,
      messageType: entry.type,
      peerDeviceId: entry.peer,
      authorize: entry.guard.authorize,
    );
    _entries.remove(messageId);
    return sent;
  }
}
