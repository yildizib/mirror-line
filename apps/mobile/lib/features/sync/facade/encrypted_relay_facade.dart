import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:cryptography/cryptography.dart'
    show SecretBoxAuthenticationError, SecretKey;
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/domain/relay_notification_payload.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';

class NotificationPullResult {
  const NotificationPullResult({required this.received, required this.hasMore});
  final int received;
  final bool hasMore;
}

/// Opaque binding of an envelope and receipt from this facade's mailbox scan.
final class ScannedObservation {
  ScannedObservation._(this._owner, this._message);
  final EncryptedRelayFacade _owner;
  final RelayMessage _message;
  String get messageType => _message.envelope.messageType;
}

/// Opaque routing data only; it grants no ACK or compaction authority.
/// The caller must capture a session fence tied to its authenticated session;
/// callback identity alone does not establish an account/session epoch.
final class VerifiedMainCallScope {
  VerifiedMainCallScope._(
    this._owner,
    this._fence,
    this._sourceDeviceId,
    this._callId,
    this._deadline,
  );
  final EncryptedRelayFacade _owner;
  final bool Function() _fence;
  final String _sourceDeviceId;
  final String _callId;
  final int _deadline;
}

/// A local evidence observation, not an ACK or cursor-advancement grant.
enum ConsumedCallUpdateEvidence { verifiedConsumed, unresolved }

/// Local SMS evidence does not authorize an ACK or cursor advance.
enum SmsObservationEvidence { verifiedLocal, unresolved }

/// Local call evidence is not ACK or cursor authority.
enum CallObservationEvidence { verifiedLocal, unresolved }

/// Unverified mailbox type metadata. Classification does not authenticate or
/// authorize the item, and unrelated/unknown items must not be discarded.
enum UnifiedObservationKind {
  incomingCall,
  incomingSms,
  callStatus,
  callInfo,
  unrelated,
  unknown,
}

/// Opaque, reusable binding to the exact envelope and receipt from one Facade.
final class UnifiedObservationItem {
  UnifiedObservationItem._(this._owner, this._message, this.kind);
  final EncryptedRelayFacade _owner;
  final RelayMessage _message;
  final UnifiedObservationKind kind;
}

final class UnifiedObservationPage {
  const UnifiedObservationPage._(this.items, this.nextCursor);
  final List<UnifiedObservationItem> items;
  final String? nextCursor;
}

final class ObservationScanPage {
  const ObservationScanPage._(
    this.observations,
    this.nextCursor, {
    this.hasCallUpdates = false,
    this.hasUnowned = false,
  });
  final List<ScannedObservation> observations;
  final String? nextCursor;

  /// Unverified raw-page type marker; it does not authorize the updates.
  final bool hasCallUpdates;

  /// Untrusted raw type metadata outside this drain's owned message types.
  final bool hasUnowned;
}

enum ObservationDrainStatus {
  quiescent,
  complete,
  more,
  cursorReset,
  superseded,
  blockedCallUpdate,
  blockedUnowned,
}

final class ObservationDrainResult {
  const ObservationDrainResult(this.status, this.pages, this.processed);
  final ObservationDrainStatus status;
  final int pages;
  final int processed;
}

typedef VerifiedRelayHandler =
    Future<void> Function(
      String messageId,
      String messageType,
      Uint8List plaintext,
    );

/// Source-signed purpose assertion; it does not prove current remote consent.
enum ObservationPurpose { callObservation, smsObservation }

/// Authenticated identity exposed only after verification and product decoding.
final class ObservationEnvelopeIdentity {
  ObservationEnvelopeIdentity._(SignedEnvelope value)
    : senderUserId = value.senderUserId,
      senderDeviceId = value.senderDeviceId,
      recipientUserId = value.recipientUserId,
      recipientDeviceId = value.recipientDeviceId,
      messageType = value.messageType,
      messageId = value.messageId,
      createdAt = value.createdAt,
      senderKeyVersion = value.senderKeyVersion,
      recipientKeyVersion = value.recipientKeyVersion;
  final String senderUserId, senderDeviceId, recipientUserId, recipientDeviceId;
  final String messageType, messageId;
  final int createdAt, senderKeyVersion, recipientKeyVersion;
}

/// Derive recipient session, roles and trust locally. The Source assertion is
/// authenticated by its signed ciphertext and does not attest live consent.
typedef ObservationAuthorization =
    Future<bool> Function({
      required ObservationEnvelopeIdentity envelope,
      required int observedAt,
      required int notAfter,
      required ObservationPurpose purpose,
    });

/// Call/SMS consent and target authorization is supplied by the owning feature.
typedef CallSmsAuthorization =
    Future<bool> Function({
      required String messageType,
      required String peerDeviceId,
      String? messageId,
    });

bool _requiresCallSmsAuthorization(String messageType) =>
    messageType.startsWith('mirrorline.call.') ||
    messageType.startsWith('mirrorline.sms.');

bool _isObservationType(String messageType) =>
    messageType == RelayCallObservation.messageType ||
    messageType == RelaySmsIncomingPayload.messageType;

Future<void> _requireCallSmsAuthorization(
  CallSmsAuthorization? authorize, {
  required String messageType,
  required String peerDeviceId,
  String? messageId,
}) async {
  var allowed = false;
  if (authorize != null) {
    try {
      allowed = await authorize(
        messageType: messageType,
        peerDeviceId: peerDeviceId,
        messageId: messageId,
      );
    } catch (_) {
      allowed = false;
    }
  }
  if (!allowed) throw const RelayMailboxException('CONSENT_REQUIRED');
}

/// Durable, account-bound relay processing. Product callbacks receive only
/// authenticated plaintext after a durable replay/dispatch claim.
class EncryptedRelayFacade {
  // Same-isolate coordination only. Other isolates/processes and generic
  // flushOutbox do not share this gate; accepted POSTs cannot be recalled.
  static final _observationOwnerTails = <(String, String), Future<void>>{};
  static final Object _observationOwnerZone = Object();
  EncryptedRelayFacade({
    required this._keys,
    required this._mailbox,
    required this._dao,
    required this._sessionCurrent,
    DateTime Function()? clock,
    Future<SecretKey> Function()? localKeyLoader,
  }) : _clock = clock ?? DateTime.now,
       _localKeyLoader = localKeyLoader ?? KeyStore.ensureLocalDatabaseKey;

  final KeyLifecycleFacade _keys;
  final RelayMailboxFacade _mailbox;
  final SyncPersistenceDao _dao;
  final Future<bool> Function() _sessionCurrent;
  final DateTime Function() _clock;
  final Future<SecretKey> Function() _localKeyLoader;

  Future<T> _withObservationOwner<T>(Future<T> Function() action) async {
    final owner = (_mailbox.userId, _mailbox.deviceId);
    final active =
        Zone.current[_observationOwnerZone] as Set<(String, String)>?;
    if (active?.contains(owner) ?? false) {
      throw StateError('Reentrant observation owner operation.');
    }
    final prior = _observationOwnerTails[owner];
    final done = Completer<void>();
    _observationOwnerTails[owner] = done.future;
    if (prior != null) await prior;
    try {
      return await runZoned(
        action,
        zoneValues: {
          _observationOwnerZone: Set<(String, String)>.unmodifiable({
            ...?active,
            owner,
          }),
        },
      );
    } finally {
      if (identical(_observationOwnerTails[owner], done.future)) {
        _observationOwnerTails.remove(owner);
      }
      done.complete();
    }
  }

  /// Immutable mailbox owner identity for Service-layer fencing.
  String get ownerUserId => _mailbox.userId;
  String get ownerDeviceId => _mailbox.deviceId;

  /// Scans one mailbox page without claiming, decrypting or acknowledging it.
  /// Returned metadata is not verified or authorized for product processing.
  /// The caller owns the continuation and must recheck its policy each time.
  Future<ObservationScanPage> scanObservationPage({
    String? cursor,
    required Future<void> Function() beforeRequest,
  }) async {
    Future<void> check() async {
      await _checkSession();
      await beforeRequest();
      await _checkSession();
    }

    await check();
    final page = await _mailbox.pull(cursor: cursor, beforeRequest: check);
    await check();
    return ObservationScanPage._(
      List.unmodifiable(
        page.envelopes
            .where(
              (message) => _isObservationType(message.envelope.messageType),
            )
            .map((message) => ScannedObservation._(this, message)),
      ),
      page.nextCursor,
      hasCallUpdates: page.envelopes.any(
        (message) =>
            message.envelope.messageType == RelayCallStatus.messageType ||
            message.envelope.messageType == RelayCallInfo.messageType,
      ),
      hasUnowned: page.envelopes.any((message) {
        final type = message.envelope.messageType;
        return !_isObservationType(type) &&
            type != RelayCallStatus.messageType &&
            type != RelayCallInfo.messageType;
      }),
    );
  }

  /// One read-only mailbox pull. All items, including unknown and unrelated
  /// types, are returned in server order. The type is unverified metadata.
  /// No local admission, ACK, cursor write or processing occurs here.
  Future<UnifiedObservationPage> scanUnifiedObservationPage({
    String? cursor,
    required Future<void> Function() beforeRequest,
  }) async {
    Future<void> check() async {
      await _checkSession();
      await beforeRequest();
      await _checkSession();
    }

    await check();
    final page = await _mailbox.pull(cursor: cursor, beforeRequest: check);
    await check();
    UnifiedObservationKind classify(String type) => switch (type) {
      RelayCallObservation.messageType => UnifiedObservationKind.incomingCall,
      RelaySmsIncomingPayload.messageType => UnifiedObservationKind.incomingSms,
      RelayCallStatus.messageType => UnifiedObservationKind.callStatus,
      RelayCallInfo.messageType => UnifiedObservationKind.callInfo,
      _
          when type.startsWith('mirrorline.call.') ||
              type.startsWith('mirrorline.sms.') =>
        UnifiedObservationKind.unknown,
      _ => UnifiedObservationKind.unrelated,
    };
    return UnifiedObservationPage._(
      List.unmodifiable(
        page.envelopes.map(
          (message) => UnifiedObservationItem._(
            this,
            message,
            classify(message.envelope.messageType),
          ),
        ),
      ),
      page.nextCursor,
    );
  }

  /// Conservative accounting unit for one retained opaque item. The envelope
  /// decode limit is in UTF-16 code units, so four UTF-8 bytes per unit plus
  /// receipt/object allowance bounds this accounting, not HTTP pre-parse memory.
  static const int unifiedItemRetentionBytes =
      SignedEnvelope.maxEncodedSize * 4 + 1024;

  /// Opaque mailbox receipt identity for invocation-local progress tracking.
  /// It grants no authority to process or acknowledge the item.
  String unifiedReceiptIdentity(UnifiedObservationItem item) {
    if (!identical(item._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    return item._message.receipt.envelopeId;
  }

  /// Only checks Facade ownership and receipt expiry; neither authenticates the
  /// envelope nor grants authority to stage, ACK, or advance a cursor.
  bool unifiedObservationReceiptCurrent(UnifiedObservationItem item) {
    if (!identical(item._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    return item._message.receipt.expiresAt.isAfter(_clock());
  }

  /// Rebinds only supported items to the existing authenticated operations.
  /// The exact scanned receipt is retained. This performs no processing; the
  /// eventual operation must independently authenticate and authorize it.
  Future<ScannedObservation> bindUnifiedObservation(
    UnifiedObservationItem item, {
    required Future<void> Function() beforeRequest,
  }) async {
    if (!identical(item._owner, this) ||
        item.kind == UnifiedObservationKind.unknown ||
        item.kind == UnifiedObservationKind.unrelated) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    await _checkSession();
    await beforeRequest();
    await _checkSession();
    return ScannedObservation._(this, item._message);
  }

  /// Unwired scan for status/info only. It neither advances a cursor nor ACKs.
  Future<ObservationScanPage> scanCallUpdatePage({
    String? cursor,
    required Future<void> Function() beforeRequest,
  }) async {
    Future<void> check() async {
      await _checkSession();
      await beforeRequest();
      await _checkSession();
    }

    await check();
    final page = await _mailbox.pull(cursor: cursor, beforeRequest: check);
    await check();
    return ObservationScanPage._(
      List.unmodifiable(
        page.envelopes
            .where(
              (message) =>
                  message.envelope.messageType == RelayCallStatus.messageType ||
                  message.envelope.messageType == RelayCallInfo.messageType,
            )
            .map((message) => ScannedObservation._(this, message)),
      ),
      page.nextCursor,
    );
  }

  /// Unwired authenticated pending staging. Caller supplies current Main-side
  /// role/trust policy and an in-memory session fence. No ACK or cursor write.
  Future<ReplayDisposition> stageScannedCallUpdate(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async => (await _stageScannedCallUpdate(
    scanned,
    authorize: authorize,
    admissionCurrent: admissionCurrent,
    includeScope: false,
  )).disposition;

  /// Returns routing data only after durable staging and a fresh policy check.
  /// A post-commit denial can leave staged data; retry with a fresh session.
  Future<({ReplayDisposition disposition, VerifiedMainCallScope? scope})>
  stageScannedCallUpdateWithScope(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) => _stageScannedCallUpdate(
    scanned,
    authorize: authorize,
    admissionCurrent: admissionCurrent,
    includeScope: true,
  );

  /// Resolve routing fields only for the originating Facade and captured fence.
  /// Rechecking that fence does not make this an authorization for any action.
  Future<
    ({
      String ownerUserId,
      String mainDeviceId,
      String sourceDeviceId,
      String callId,
    })
  >
  resolveVerifiedMainCallScope(
    VerifiedMainCallScope scope, {
    required String ownerUserId,
    required bool Function() sessionCurrent,
  }) async {
    if (!identical(scope._owner, this) ||
        !identical(scope._fence, sessionCurrent) ||
        ownerUserId != _mailbox.userId ||
        !sessionCurrent() ||
        scope._deadline <= _clock().millisecondsSinceEpoch) {
      throw const RelayMailboxException('CONSENT_REQUIRED');
    }
    await _checkSession();
    if (!sessionCurrent() ||
        scope._deadline <= _clock().millisecondsSinceEpoch) {
      throw const RelayMailboxException('CONSENT_REQUIRED');
    }
    return (
      ownerUserId: _mailbox.userId,
      mainDeviceId: _mailbox.deviceId,
      sourceDeviceId: scope._sourceDeviceId,
      callId: scope._callId,
    );
  }

  Future<({ReplayDisposition disposition, VerifiedMainCallScope? scope})>
  _stageScannedCallUpdate(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
    required bool includeScope,
  }) async {
    if (!identical(scanned._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final message = scanned._message;
    final envelope = message.envelope;
    if ((envelope.messageType != RelayCallStatus.messageType &&
            envelope.messageType != RelayCallInfo.messageType) ||
        envelope.senderUserId != _mailbox.userId ||
        envelope.recipientUserId != _mailbox.userId ||
        envelope.recipientDeviceId != _mailbox.deviceId ||
        envelope.senderDeviceId == _mailbox.deviceId ||
        !message.receipt.expiresAt.isAfter(_clock())) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    await _checkSession();
    envelope.validate();
    final plaintext = await _keys.decryptFromPeer(envelope);
    final (
      callId,
      sequence,
      observedAt,
      notAfter,
    ) = switch (envelope.messageType) {
      RelayCallStatus.messageType => (() {
        final value = RelayCallStatus.decode(plaintext);
        return (value.callId, value.sequence, value.observedAt, value.notAfter);
      })(),
      _ => (() {
        final value = RelayCallInfo.decode(plaintext);
        return (value.callId, value.sequence, value.observedAt, value.notAfter);
      })(),
    };
    if (observedAt >
        message.receipt.acceptedAt
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final identity = ObservationEnvelopeIdentity._(envelope);
    bool current() =>
        admissionCurrent() &&
        message.receipt.expiresAt.isAfter(_clock()) &&
        notAfter > _clock().millisecondsSinceEpoch;
    Future<void> check() async {
      await _checkSession();
      if (!current() ||
          !await authorize(
            envelope: identity,
            observedAt: observedAt,
            notAfter: notAfter,
            purpose: ObservationPurpose.callObservation,
          )) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
      await _checkSession();
      if (!current()) throw const RelayMailboxException('CONSENT_REQUIRED');
    }

    await check();
    final token = await CallScopeToken.deriveMain(
      localKey: await _localKeyLoader(),
      ownerUserId: _mailbox.userId,
      mainDeviceId: _mailbox.deviceId,
      sourceDeviceId: envelope.senderDeviceId,
      callId: callId,
    );
    await check();
    await _rememberKeys(envelope);
    await check();
    final row = _record(envelope, 'inbox', receipt: message.receipt);
    final stored = await _dao.storeEnvelope(row, admissionCurrent: current);
    if (stored == ReplayDisposition.conflict) {
      return (disposition: stored, scope: null);
    }
    await check();
    final disposition = await _dao.encryptAndStageMainCallUpdate(
      row,
      callToken: token,
      sequence: sequence,
      validatedPayload: utf8.decode(plaintext),
      observedAt: observedAt,
      deadline: notAfter,
      createdAt: message.receipt.acceptedAt.millisecondsSinceEpoch,
      beforeCommit: check,
      admissionCurrent: current,
    );
    if (!includeScope || disposition == ReplayDisposition.conflict) {
      return (disposition: disposition, scope: null);
    }
    await check();
    return (
      disposition: disposition,
      scope: VerifiedMainCallScope._(
        this,
        admissionCurrent,
        envelope.senderDeviceId,
        callId,
        notAfter < message.receipt.expiresAt.millisecondsSinceEpoch
            ? notAfter
            : message.receipt.expiresAt.millisecondsSinceEpoch,
      ),
    );
  }

  /// ACKs only this facade's exact scanned update after durable consumed proof,
  /// checkpoint, incoming history and replay evidence are revalidated. This
  /// unwired method never changes a cursor. Caller owns current Main role/trust
  /// policy; remote revocation cannot be atomic with SQLite or the HTTP ACK.
  Future<void> acknowledgeConsumedCallUpdate(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    final evidence = await _consumedCallUpdateEvidence(
      scanned,
      authorize: authorize,
      admissionCurrent: admissionCurrent,
    );
    Future<void> requireEvidence() async {
      if (!await evidence.verify()) {
        throw const RelayMailboxException('ENVELOPE_STATE_INVALID');
      }
    }

    await requireEvidence();
    await _mailbox.acknowledge(
      scanned._message.receipt.envelopeId,
      beforeRequest: requireEvidence,
    );
    await evidence.check();
  }

  /// Inspects one exact scanned call update's local durable evidence only.
  /// Unresolved includes missing or incomplete evidence; malformed local rows
  /// may throw. This does not ACK the mailbox receipt or grant cursor authority;
  /// evidence and policy must be checked again before any later action.
  Future<ConsumedCallUpdateEvidence> inspectConsumedCallUpdate(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    final evidence = await _consumedCallUpdateEvidence(
      scanned,
      authorize: authorize,
      admissionCurrent: admissionCurrent,
    );
    return await evidence.verify()
        ? ConsumedCallUpdateEvidence.verifiedConsumed
        : ConsumedCallUpdateEvidence.unresolved;
  }

  Future<({Future<bool> Function() verify, Future<void> Function() check})>
  _consumedCallUpdateEvidence(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    if (!identical(scanned._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final message = scanned._message;
    final envelope = message.envelope;
    if ((envelope.messageType != RelayCallStatus.messageType &&
            envelope.messageType != RelayCallInfo.messageType) ||
        envelope.senderUserId != _mailbox.userId ||
        envelope.recipientUserId != _mailbox.userId ||
        envelope.recipientDeviceId != _mailbox.deviceId ||
        envelope.senderDeviceId == _mailbox.deviceId ||
        !message.receipt.expiresAt.isAfter(_clock())) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    await _checkSession();
    envelope.validate();
    final plaintext = await _keys.decryptFromPeer(envelope);
    final (
      callId,
      sequence,
      observedAt,
      notAfter,
    ) = switch (envelope.messageType) {
      RelayCallStatus.messageType => (() {
        final value = RelayCallStatus.decode(plaintext);
        return (value.callId, value.sequence, value.observedAt, value.notAfter);
      })(),
      _ => (() {
        final value = RelayCallInfo.decode(plaintext);
        return (value.callId, value.sequence, value.observedAt, value.notAfter);
      })(),
    };
    if (observedAt >
        message.receipt.acceptedAt
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final identity = ObservationEnvelopeIdentity._(envelope);
    bool current() =>
        admissionCurrent() &&
        message.receipt.expiresAt.isAfter(_clock()) &&
        notAfter > _clock().millisecondsSinceEpoch;
    Future<void> check() async {
      await _checkSession();
      if (!current() ||
          !await authorize(
            envelope: identity,
            observedAt: observedAt,
            notAfter: notAfter,
            purpose: ObservationPurpose.callObservation,
          )) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
      await _checkSession();
      if (!current()) throw const RelayMailboxException('CONSENT_REQUIRED');
    }

    await check();
    final token = await CallScopeToken.deriveMain(
      localKey: await _localKeyLoader(),
      ownerUserId: _mailbox.userId,
      mainDeviceId: _mailbox.deviceId,
      sourceDeviceId: envelope.senderDeviceId,
      callId: callId,
    );
    await check();
    final row = _record(envelope, 'inbox', receipt: message.receipt);
    Future<bool> verify() async {
      await check();
      final valid = await _dao.verifyConsumedMainCallUpdate(
        row,
        callToken: token,
        sequence: sequence,
        beforeCheck: check,
        admissionCurrent: current,
      );
      await check();
      return valid;
    }

    return (verify: verify, check: check);
  }

  /// Inspects one SMS projection and replay tombstone without writing or ACKing.
  /// A positive result is not mailbox completion or cursor authority.
  Future<SmsObservationEvidence> inspectSmsObservation(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    if (!identical(scanned._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final message = scanned._message;
    final envelope = message.envelope;
    if (envelope.messageType != RelaySmsIncomingPayload.messageType ||
        envelope.senderUserId != _mailbox.userId ||
        envelope.recipientUserId != _mailbox.userId ||
        envelope.recipientDeviceId != _mailbox.deviceId ||
        envelope.senderDeviceId == _mailbox.deviceId ||
        !message.receipt.expiresAt.isAfter(_clock())) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    await _checkSession();
    envelope.validate();
    final plaintext = await _keys.decryptFromPeer(envelope);
    final payload = RelaySmsIncomingPayload.decode(plaintext);
    if (payload.timestamp >
        message.receipt.acceptedAt
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final identity = ObservationEnvelopeIdentity._(envelope);
    bool current() =>
        admissionCurrent() &&
        message.receipt.expiresAt.isAfter(_clock()) &&
        payload.notAfter > _clock().millisecondsSinceEpoch;
    Future<void> check() async {
      await _checkSession();
      if (!current() ||
          !await authorize(
            envelope: identity,
            observedAt: payload.timestamp,
            notAfter: payload.notAfter,
            purpose: ObservationPurpose.smsObservation,
          )) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
      await _checkSession();
      if (!current()) throw const RelayMailboxException('CONSENT_REQUIRED');
    }

    await check();
    final row = _record(envelope, 'inbox', receipt: message.receipt);
    final evidence = await _dao.readSmsObservationEvidence(
      row,
      admissionCurrent: current,
    );
    await check();
    if (evidence == null) return SmsObservationEvidence.unresolved;
    final key = await _localKeyLoader();
    await check();
    final encrypted = evidence.history['encrypted_payload'];
    if (encrypted is! String || !LocalStorageCrypto.isEncrypted(encrypted)) {
      throw StateError('Invalid SMS evidence ciphertext.');
    }
    final decoded = await LocalStorageCrypto.decrypt(key, encrypted);
    await check();
    if (decoded == null) throw StateError('SMS evidence decryption failed.');
    final stored = StoredRelayObservation.decode(decoded);
    if (stored.ownerUserId != row.recipientUserId ||
        stored.ownerDeviceId != row.recipientDeviceId ||
        stored.senderUserId != row.senderUserId ||
        stored.senderDeviceId != row.senderDeviceId ||
        stored.messageId != row.messageId ||
        stored.messageType != row.messageType ||
        stored.observedAt != payload.timestamp ||
        evidence.history['observed_at'] != payload.timestamp ||
        stored.payload != utf8.decode(plaintext)) {
      throw StateError('Invalid SMS evidence binding.');
    }
    final unchanged = await _dao.readSmsObservationEvidence(
      row,
      admissionCurrent: current,
      expected: evidence,
    );
    await check();
    return unchanged == null
        ? SmsObservationEvidence.unresolved
        : SmsObservationEvidence.verifiedLocal;
  }

  /// Inspects one incoming call projection and replay tombstone without writing or ACKing.
  /// A positive result is not mailbox completion or cursor authority.
  Future<CallObservationEvidence> inspectCallObservation(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    if (!identical(scanned._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final message = scanned._message;
    final envelope = message.envelope;
    if (envelope.messageType != RelayCallObservation.messageType ||
        envelope.senderUserId != _mailbox.userId ||
        envelope.recipientUserId != _mailbox.userId ||
        envelope.recipientDeviceId != _mailbox.deviceId ||
        envelope.senderDeviceId == _mailbox.deviceId ||
        !message.receipt.expiresAt.isAfter(_clock())) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    await _checkSession();
    envelope.validate();
    final plaintext = await _keys.decryptFromPeer(envelope);
    final payload = RelayCallObservation.decode(plaintext);
    if (payload.observedAt >
        message.receipt.acceptedAt
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final identity = ObservationEnvelopeIdentity._(envelope);
    bool current() =>
        admissionCurrent() &&
        message.receipt.expiresAt.isAfter(_clock()) &&
        payload.notAfter > _clock().millisecondsSinceEpoch;
    Future<void> check() async {
      await _checkSession();
      if (!current() ||
          !await authorize(
            envelope: identity,
            observedAt: payload.observedAt,
            notAfter: payload.notAfter,
            purpose: ObservationPurpose.callObservation,
          )) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
      await _checkSession();
      if (!current()) throw const RelayMailboxException('CONSENT_REQUIRED');
    }

    await check();
    final row = _record(envelope, 'inbox', receipt: message.receipt);
    final scopeKey = await _localKeyLoader();
    await check();
    final token = await CallScopeToken.deriveMain(
      localKey: scopeKey,
      ownerUserId: row.recipientUserId,
      mainDeviceId: row.recipientDeviceId,
      sourceDeviceId: row.senderDeviceId,
      callId: payload.callId,
    );
    await check();
    final evidence = await _dao.readCallObservationEvidence(
      row,
      callToken: token,
      admissionCurrent: current,
    );
    await check();
    if (evidence == null) return CallObservationEvidence.unresolved;
    final key = await _localKeyLoader();
    await check();
    final encrypted = evidence.history['encrypted_payload'];
    if (encrypted is! String || !LocalStorageCrypto.isEncrypted(encrypted)) {
      throw StateError('Invalid call evidence ciphertext.');
    }
    final decoded = await LocalStorageCrypto.decrypt(key, encrypted);
    await check();
    if (decoded == null) throw StateError('Call evidence decryption failed.');
    final stored = StoredRelayObservation.decode(decoded);
    if (stored.ownerUserId != row.recipientUserId ||
        stored.ownerDeviceId != row.recipientDeviceId ||
        stored.senderUserId != row.senderUserId ||
        stored.senderDeviceId != row.senderDeviceId ||
        stored.messageId != row.messageId ||
        stored.messageType != row.messageType ||
        stored.observedAt != payload.observedAt ||
        evidence.history['observed_at'] != payload.observedAt ||
        evidence.index['observed_at'] != payload.observedAt ||
        stored.payload != utf8.decode(plaintext)) {
      throw StateError('Invalid call evidence binding.');
    }
    final storedCall = RelayCallObservation.decode(utf8.encode(stored.payload));
    final derived = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: row.recipientUserId,
      mainDeviceId: row.recipientDeviceId,
      sourceDeviceId: row.senderDeviceId,
      callId: storedCall.callId,
    );
    await check();
    if (!listEquals(derived, token)) {
      throw StateError('Invalid call evidence token.');
    }
    final unchanged = await _dao.readCallObservationEvidence(
      row,
      callToken: token,
      admissionCurrent: current,
      expected: evidence,
    );
    await check();
    return unchanged == null
        ? CallObservationEvidence.unresolved
        : CallObservationEvidence.verifiedLocal;
  }

  /// ACKs one exact scanned incoming observation after local durable evidence
  /// and current policy are checked again at the HTTP request boundary. A lost
  /// response or post-request denial leaves the remote ACK outcome uncertain.
  Future<void> acknowledgeStoredObservation(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    Future<void> requireEvidence() async {
      final valid = switch (scanned.messageType) {
        RelayCallObservation.messageType =>
          await inspectCallObservation(
                scanned,
                authorize: authorize,
                admissionCurrent: admissionCurrent,
              ) ==
              CallObservationEvidence.verifiedLocal,
        RelaySmsIncomingPayload.messageType =>
          await inspectSmsObservation(
                scanned,
                authorize: authorize,
                admissionCurrent: admissionCurrent,
              ) ==
              SmsObservationEvidence.verifiedLocal,
        _ => throw const RelayMailboxException('ENVELOPE_INVALID'),
      };
      if (!valid) throw const RelayMailboxException('ENVELOPE_STATE_INVALID');
    }

    await requireEvidence();
    await _mailbox.acknowledge(
      scanned._message.receipt.envelopeId,
      beforeRequest: requireEvidence,
    );
    await requireEvidence();
  }

  /// Processes one scanned observation; no cursor or production wiring is
  /// implied. The policy validates the receiver's current session and trust;
  /// Source's signed assertion does not prove live consent or recall an envelope
  /// accepted before withdrawal. Sender event time may lead the server receipt
  /// by at most five minutes. Unrelated types are never acknowledged.
  Future<ReplayDisposition> processObservation(
    ScannedObservation scanned, {
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
  }) async {
    if (!identical(scanned._owner, this)) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    final message = scanned._message;
    final envelope = message.envelope;
    if (!_isObservationType(envelope.messageType) ||
        envelope.senderUserId != _mailbox.userId ||
        envelope.recipientUserId != _mailbox.userId ||
        envelope.recipientDeviceId != _mailbox.deviceId ||
        envelope.senderDeviceId == _mailbox.deviceId ||
        !message.receipt.expiresAt.isAfter(_clock())) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    await _checkSession();
    envelope.validate();
    final plaintext = await _keys.decryptFromPeer(envelope);
    final (observedAt, notAfter) = switch (envelope.messageType) {
      RelayCallObservation.messageType => (() {
        final value = RelayCallObservation.decode(plaintext);
        return (value.observedAt, value.notAfter);
      })(),
      RelaySmsIncomingPayload.messageType => (() {
        final value = RelaySmsIncomingPayload.decode(plaintext);
        return (value.timestamp, value.notAfter);
      })(),
      _ => throw const RelayMailboxException('ENVELOPE_INVALID'),
    };
    final purpose = envelope.messageType == RelayCallObservation.messageType
        ? ObservationPurpose.callObservation
        : ObservationPurpose.smsObservation;
    final identity = ObservationEnvelopeIdentity._(envelope);
    if (observedAt >
        message.receipt.acceptedAt
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch) {
      throw const RelayMailboxException('ENVELOPE_INVALID');
    }
    Future<void> check() async {
      await _checkSession();
      if (!message.receipt.expiresAt.isAfter(_clock()) ||
          notAfter <= _clock().millisecondsSinceEpoch ||
          !await authorize(
            envelope: identity,
            observedAt: observedAt,
            notAfter: notAfter,
            purpose: purpose,
          )) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
      await _checkSession();
      if (!message.receipt.expiresAt.isAfter(_clock()) ||
          notAfter <= _clock().millisecondsSinceEpoch ||
          !await authorize(
            envelope: identity,
            observedAt: observedAt,
            notAfter: notAfter,
            purpose: purpose,
          )) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
      if (!message.receipt.expiresAt.isAfter(_clock()) ||
          notAfter <= _clock().millisecondsSinceEpoch) {
        throw const RelayMailboxException('CONSENT_REQUIRED');
      }
    }

    await check();
    await _rememberKeys(envelope);
    await check();
    final row = _record(envelope, 'inbox', receipt: message.receipt);
    final stored = await _dao.storeEnvelope(row);
    if (stored == ReplayDisposition.conflict) return stored;
    bool current() =>
        admissionCurrent() &&
        message.receipt.expiresAt.isAfter(_clock()) &&
        notAfter > _clock().millisecondsSinceEpoch;
    final validatedPayload = utf8.decode(plaintext);
    final result = envelope.messageType == RelayCallObservation.messageType
        ? await _dao.encryptAndCompleteIndexedCall(
            row,
            validatedPayload: validatedPayload,
            beforeCommit: check,
            admissionCurrent: current,
          )
        : await _dao.encryptAndCompleteRelayObservation(
            row,
            validatedPayload: validatedPayload,
            observedAt: observedAt,
            beforeCommit: check,
            admissionCurrent: current,
          );
    if (result == ReplayDisposition.conflict) return result;
    await check();
    await acknowledgeStoredObservation(
      scanned,
      authorize: authorize,
      admissionCurrent: current,
    );
    return result;
  }

  /// Bounded conservative drain: every page is a fresh null-cursor pull.
  /// Quiescent means only that this pull returned no visible messages. No
  /// shared cursor is read or written; retry always begins from the head.
  Future<ObservationDrainResult> drainFreshObservationPages({
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
    int maxPages = 20,
  }) async {
    if (maxPages < 1 || maxPages > 20) {
      throw ArgumentError('Invalid observation page budget.');
    }
    Future<void> check() async {
      if (!admissionCurrent()) {
        throw StateError('Observation session unavailable.');
      }
      await _checkSession();
      await beforeRequest();
      await _checkSession();
      if (!admissionCurrent()) {
        throw StateError('Observation session unavailable.');
      }
    }

    Future<bool> guardedAuthorization({
      required ObservationEnvelopeIdentity envelope,
      required int observedAt,
      required int notAfter,
      required ObservationPurpose purpose,
    }) async {
      await check();
      final allowed = await authorize(
        envelope: envelope,
        observedAt: observedAt,
        notAfter: notAfter,
        purpose: purpose,
      );
      await check();
      return allowed;
    }

    final seen = <String>{};
    var processed = 0;
    for (var pageCount = 0; pageCount < maxPages; pageCount++) {
      await check();
      final page = await scanObservationPage(beforeRequest: check);
      await check();
      if (page.observations.isEmpty &&
          !page.hasUnowned &&
          !page.hasCallUpdates) {
        return ObservationDrainResult(
          ObservationDrainStatus.quiescent,
          pageCount + 1,
          processed,
        );
      }
      for (final observation in page.observations) {
        if (!seen.add(observation._message.receipt.envelopeId)) {
          throw const RelayMailboxException('MAILBOX_NO_PROGRESS');
        }
        await check();
        final result = await processObservation(
          observation,
          authorize: guardedAuthorization,
          admissionCurrent: admissionCurrent,
        );
        await check();
        if (result == ReplayDisposition.conflict) {
          throw const RelayMailboxException('ENVELOPE_REPLAYED');
        }
        processed++;
      }
      if (page.hasUnowned) {
        return ObservationDrainResult(
          ObservationDrainStatus.blockedUnowned,
          pageCount + 1,
          processed,
        );
      }
      if (page.hasCallUpdates) {
        return ObservationDrainResult(
          ObservationDrainStatus.blockedCallUpdate,
          pageCount + 1,
          processed,
        );
      }
    }
    await check();
    return ObservationDrainResult(
      ObservationDrainStatus.more,
      maxPages,
      processed,
    );
  }

  /// Unwired bounded scan. [beforeRequest] fences the captured local session
  /// generation; [authorize] must independently validate current Main-side
  /// purpose, sender/target, trust, capability and freshness for each event.
  /// Neither callback implies a remote Source consent assertion.
  /// Both callbacks must be side-effect-free and safe to invoke repeatedly;
  /// repeated checks narrow async races but do not make revocation atomic.
  Future<ObservationDrainResult> drainObservationPages({
    required Future<void> Function() beforeRequest,
    required ObservationAuthorization authorize,
    required bool Function() admissionCurrent,
    int maxPages = 20,
  }) async {
    if (maxPages < 1 || maxPages > 20) {
      throw ArgumentError('Invalid observation page budget.');
    }
    Future<void> check() async {
      await _checkSession();
      await beforeRequest();
      await _checkSession();
      await beforeRequest();
    }

    Future<bool> guardedAuthorization({
      required ObservationEnvelopeIdentity envelope,
      required int observedAt,
      required int notAfter,
      required ObservationPurpose purpose,
    }) async {
      await check();
      final allowed = await authorize(
        envelope: envelope,
        observedAt: observedAt,
        notAfter: notAfter,
        purpose: purpose,
      );
      await check();
      return allowed &&
          await authorize(
            envelope: envelope,
            observedAt: observedAt,
            notAfter: notAfter,
            purpose: purpose,
          );
    }

    await check();
    var state = await _dao.observationMailboxCursor(
      _mailbox.userId,
      _mailbox.deviceId,
    );
    final seen = <String>{?state.cursor};
    var pages = 0;
    var processed = 0;
    while (pages < maxPages) {
      final ObservationScanPage page;
      try {
        page = await scanObservationPage(
          cursor: state.cursor,
          beforeRequest: check,
        );
      } on RelayMailboxException catch (error) {
        if (error.code != 'MAILBOX_CURSOR_INVALID' || state.cursor == null) {
          rethrow;
        }
        final reset = await _dao.compareAndSetObservationCursor(
          userId: _mailbox.userId,
          deviceId: _mailbox.deviceId,
          expectedRevision: state.revision,
          nextCursor: null,
          beforeCommit: check,
          admissionCurrent: admissionCurrent,
        );
        await check();
        return ObservationDrainResult(
          reset
              ? ObservationDrainStatus.cursorReset
              : ObservationDrainStatus.superseded,
          pages,
          processed,
        );
      }
      if (page.nextCursor != null && !seen.add(page.nextCursor!)) {
        throw const RelayMailboxException('MAILBOX_CURSOR_INVALID');
      }
      for (final observation in page.observations) {
        final result = await processObservation(
          observation,
          authorize: guardedAuthorization,
          admissionCurrent: admissionCurrent,
        );
        if (result == ReplayDisposition.conflict) {
          throw const RelayMailboxException('ENVELOPE_REPLAYED');
        }
        processed++;
      }
      if (page.hasUnowned) {
        await check();
        return ObservationDrainResult(
          ObservationDrainStatus.blockedUnowned,
          pages + 1,
          processed,
        );
      }
      if (page.hasCallUpdates) {
        await check();
        return ObservationDrainResult(
          ObservationDrainStatus.blockedCallUpdate,
          pages + 1,
          processed,
        );
      }
      final advanced = await _dao.compareAndSetObservationCursor(
        userId: _mailbox.userId,
        deviceId: _mailbox.deviceId,
        expectedRevision: state.revision,
        nextCursor: page.nextCursor,
        beforeCommit: check,
        admissionCurrent: admissionCurrent,
      );
      await check();
      if (!advanced) {
        return ObservationDrainResult(
          ObservationDrainStatus.superseded,
          pages,
          processed,
        );
      }
      pages++;
      state = (cursor: page.nextCursor, revision: state.revision + 1);
      if (state.cursor == null) {
        return ObservationDrainResult(
          ObservationDrainStatus.complete,
          pages,
          processed,
        );
      }
    }
    return ObservationDrainResult(
      ObservationDrainStatus.more,
      pages,
      processed,
    );
  }

  Future<void> _checkTest(Future<bool> Function() consentCurrent) async {
    await _checkSession();
    if (!await consentCurrent()) {
      throw const RelayMailboxException('CONSENT_REQUIRED');
    }
  }

  Future<String> enqueueTest(
    String peerDeviceId, {
    required Future<bool> Function() consentCurrent,
  }) async {
    await _checkTest(consentCurrent);
    final envelope = await _keys.encryptForPeer(
      peerDeviceId: peerDeviceId,
      messageType: syntheticTestMessageType,
      plaintext: utf8.encode(syntheticTestPayload),
    );
    await _checkTest(consentCurrent);
    await _rememberKeys(envelope);
    await _checkTest(consentCurrent);
    final stored = await _dao.storeEnvelope(
      _record(envelope, 'outbox'),
      syntheticTest: true,
    );
    if (stored != ReplayDisposition.accepted) {
      throw const RelayMailboxException('ENVELOPE_REPLAYED');
    }
    return envelope.messageId;
  }

  Future<int> flushTestOutbox(
    String peerDeviceId, {
    required Future<bool> Function() consentCurrent,
  }) async {
    await _checkTest(consentCurrent);
    final pending = await _dao.pendingEnvelopes(
      'outbox',
      userId: _mailbox.userId,
      deviceId: _mailbox.deviceId,
      peerDeviceId: peerDeviceId,
      messageType: syntheticTestMessageType,
      syntheticTestOnly: true,
      limit: 50,
    );
    var sent = 0;
    for (final row in pending) {
      final local = await _keys.synchronize();
      final peer = await _keys.trustedPeerKey(peerDeviceId);
      if (local.recoveryRequired ||
          local.activeKeyVersion != row.senderKeyVersion ||
          peer.keyVersion != row.recipientKeyVersion) {
        throw const RelayMailboxException('KEY_VERSION_INVALID');
      }
      await _checkTest(consentCurrent);
      await _mailbox.send(
        _signed(row),
        beforeRequest: () => _checkTest(consentCurrent),
      );
      // Persist server acceptance even if consent is withdrawn during send:
      // resending an accepted envelope must not be mistaken for a new result.
      if (await _dao.completeTestEnvelope(row)) sent++;
    }
    return sent;
  }

  Future<({int dispatched, int uncertain, int rejected})> pullTestNext(
    String peerDeviceId, {
    required Future<bool> Function() consentCurrent,
  }) async {
    await _checkTest(consentCurrent);
    final user = _mailbox.userId;
    final device = _mailbox.deviceId;
    final cursor = await _dao.testCursor(user, device, peerDeviceId);
    await _checkTest(consentCurrent);
    RelayMailboxPage page;
    try {
      page = await _mailbox.pull(
        cursor: cursor,
        beforeRequest: () => _checkTest(consentCurrent),
      );
    } on RelayMailboxException catch (error) {
      if (error.code != 'MAILBOX_CURSOR_INVALID' || cursor == null) rethrow;
      await _checkTest(consentCurrent);
      await _dao.setTestCursor(user, device, peerDeviceId, null);
      await _checkTest(consentCurrent);
      page = await _mailbox.pull(
        beforeRequest: () => _checkTest(consentCurrent),
      );
    }
    var dispatched = 0;
    var uncertain = 0;
    var rejected = 0;
    for (final message in page.envelopes) {
      final envelope = message.envelope;
      if (envelope.senderDeviceId != peerDeviceId ||
          envelope.messageType != syntheticTestMessageType) {
        continue;
      }
      await _checkTest(consentCurrent);
      if (!message.receipt.expiresAt.isAfter(_clock())) {
        rejected++;
        continue;
      }
      final row = _record(envelope, 'inbox', receipt: message.receipt);
      final Uint8List plaintext;
      try {
        plaintext = await _keys.decryptFromPeer(envelope);
      } on KeyLifecycleException catch (error) {
        if (error.code == 'NETWORK_UNAVAILABLE' ||
            error.code.startsWith('AUTH_')) {
          rethrow;
        }
        rejected++;
        continue;
      }
      if (base64Encode(plaintext) !=
          base64Encode(utf8.encode(syntheticTestPayload))) {
        rejected++;
        continue;
      }
      if (await _dao.completedReplay(row)) {
        await _checkTest(consentCurrent);
        await _mailbox.acknowledge(
          message.receipt.envelopeId,
          beforeRequest: () => _checkTest(consentCurrent),
        );
        continue;
      }
      await _checkTest(consentCurrent);
      await _rememberKeys(envelope);
      await _checkTest(consentCurrent);
      final result = await _dao.storeEnvelope(row);
      if (result == ReplayDisposition.conflict) {
        rejected++;
        continue;
      }
      await _checkTest(consentCurrent);
      if (await _dao.completeTestEnvelope(row)) {
        dispatched++;
      } else if (!await _dao.completedReplay(row)) {
        await _checkTest(consentCurrent);
        await _dao.rememberUncertainTest(row);
        uncertain++;
        continue;
      }
      await _checkTest(consentCurrent);
      await _mailbox.acknowledge(
        message.receipt.envelopeId,
        beforeRequest: () => _checkTest(consentCurrent),
      );
    }
    await _checkTest(consentCurrent);
    await _dao.setTestCursor(user, device, peerDeviceId, page.nextCursor);
    return (dispatched: dispatched, uncertain: uncertain, rejected: rejected);
  }

  Future<({int queued, int accepted, int received, int uncertain})> testCounts(
    String peerDeviceId,
  ) async {
    await _checkSession();
    final result = await _dao.testCounts(
      _mailbox.userId,
      _mailbox.deviceId,
      peerDeviceId,
    );
    await _checkSession();
    return result;
  }

  Future<String> enqueue({
    required String peerDeviceId,
    required String messageType,
    required List<int> plaintext,
    Future<void> Function()? beforeStore,
    CallSmsAuthorization? authorizeCallSms,
    bool Function({
      required String messageId,
      required String messageType,
      required String peerDeviceId,
    })?
    admissionCurrent,
  }) async {
    if (messageType == RelayCallObservation.messageType ||
        messageType == RelayCallStatus.messageType ||
        messageType == RelayCallInfo.messageType) {
      throw const RelayMailboxException('CALL_SEQUENCE_REQUIRED');
    }
    if (messageType == syntheticTestMessageType) {
      throw const RelayMailboxException('ENVELOPE_TYPE_RESERVED');
    }
    await _checkSession();
    if (_requiresCallSmsAuthorization(messageType)) {
      await _requireCallSmsAuthorization(
        authorizeCallSms,
        messageType: messageType,
        peerDeviceId: peerDeviceId,
      );
    }
    if (beforeStore != null) await beforeStore();
    final envelope = await _keys.encryptForPeer(
      peerDeviceId: peerDeviceId,
      messageType: messageType,
      plaintext: plaintext,
    );
    await _checkSession();
    await _rememberKeys(envelope);
    if (beforeStore != null) await beforeStore();
    if (_requiresCallSmsAuthorization(messageType)) {
      await _requireCallSmsAuthorization(
        authorizeCallSms,
        messageType: messageType,
        peerDeviceId: peerDeviceId,
        messageId: envelope.messageId,
      );
      await _checkSession();
    }
    final stored = await _dao.storeEnvelope(
      _record(envelope, 'outbox'),
      admissionCurrent: admissionCurrent == null
          ? null
          : () => admissionCurrent(
              messageId: envelope.messageId,
              messageType: envelope.messageType,
              peerDeviceId: envelope.recipientDeviceId,
            ),
    );
    if (stored != ReplayDisposition.accepted) {
      throw const RelayMailboxException('ENVELOPE_REPLAYED');
    }
    return envelope.messageId;
  }

  /// Atomically admits one Source call event and its per-scope sequence.
  /// Each failed CAS discards its envelope and attempt-specific guard.
  Future<({String messageId, T guard})> enqueueSequencedCall<T>({
    required String peerDeviceId,
    required String callId,
    required String messageType,
    required List<int> Function(int sequence) buildPayload,
    required T Function() newGuard,
    required CallSmsAuthorization Function(T guard) authorization,
    required bool Function(T guard, String id, String type, String peer)
    admissionCurrent,
  }) async {
    final incoming = messageType == RelayCallObservation.messageType;
    if (!incoming &&
        messageType != RelayCallStatus.messageType &&
        messageType != RelayCallInfo.messageType) {
      throw ArgumentError('Invalid sequenced call type.');
    }
    await _checkSession();
    final token = await CallScopeToken.derive(
      localKey: await _localKeyLoader(),
      ownerUserId: ownerUserId,
      ownerDeviceId: ownerDeviceId,
      peerDeviceId: peerDeviceId,
      callId: callId,
    );
    for (var attempt = 0; attempt < 8; attempt++) {
      await _checkSession();
      final last = await _dao.lastCallSequence(
        userId: ownerUserId,
        sourceDeviceId: ownerDeviceId,
        peerDeviceId: peerDeviceId,
        callToken: token,
      );
      if ((incoming && last != null) || (!incoming && last == null)) {
        throw StateError('Call sequence scope unavailable.');
      }
      if (last == maxCallUpdateSequence) {
        throw StateError('Call sequence exhausted.');
      }
      final sequence = incoming ? 0 : last! + 1;
      final payload = buildPayload(sequence);
      final (payloadId, payloadSequence) = switch (messageType) {
        RelayCallObservation.messageType => (() {
          final value = RelayCallObservation.decode(payload);
          return (value.callId, value.sequence);
        })(),
        RelayCallStatus.messageType => (() {
          final value = RelayCallStatus.decode(payload);
          return (value.callId, value.sequence);
        })(),
        _ => (() {
          final value = RelayCallInfo.decode(payload);
          return (value.callId, value.sequence);
        })(),
      };
      if (payloadId != callId || payloadSequence != sequence) {
        throw StateError('Call payload scope mismatch.');
      }
      final guard = newGuard();
      final authorize = authorization(guard);
      await _requireCallSmsAuthorization(
        authorize,
        messageType: messageType,
        peerDeviceId: peerDeviceId,
      );
      final envelope = await _keys.encryptForPeer(
        peerDeviceId: peerDeviceId,
        messageType: messageType,
        plaintext: payload,
      );
      await _checkSession();
      await _rememberKeys(envelope);
      await _requireCallSmsAuthorization(
        authorize,
        messageType: messageType,
        peerDeviceId: peerDeviceId,
        messageId: envelope.messageId,
      );
      await _checkSession();
      final accepted = await _dao.admitCallEnvelope(
        envelope: _record(envelope, 'outbox'),
        callToken: token,
        sequence: sequence,
        admissionCurrent: () => admissionCurrent(
          guard,
          envelope.messageId,
          envelope.messageType,
          envelope.recipientDeviceId,
        ),
      );
      if (accepted) return (messageId: envelope.messageId, guard: guard);
    }
    throw StateError('Call sequence contention exceeded.');
  }

  /// Unwired local cleanup; [ownerCurrent] must be a synchronous in-memory
  /// owner/session-generation fence. This cannot recall an accepted POST.
  Future<int> cleanupObservationOutbox({
    required bool Function() ownerCurrent,
  }) => _withObservationOwner(() async {
    await _checkSession();
    if (!ownerCurrent()) {
      throw const RelayMailboxException('AUTH_SESSION_EXPIRED');
    }
    await _checkSession();
    return _dao.cleanupObservationOutbox(
      userId: _mailbox.userId,
      deviceId: _mailbox.deviceId,
      ownerCurrent: ownerCurrent,
    );
  });

  /// Flushes only the specified observation under a caller-owned lease guard.
  /// A successful server response is recorded even if consent changes after
  /// acceptance; a lost response retains the original row for exact retry.
  Future<bool> flushObservation({
    required String messageId,
    required String messageType,
    required String peerDeviceId,
    required CallSmsAuthorization authorize,
  }) => _withObservationOwner(() async {
    Future<void> check() async {
      await _checkSession();
      await _requireCallSmsAuthorization(
        authorize,
        messageType: messageType,
        peerDeviceId: peerDeviceId,
        messageId: messageId,
      );
      await _checkSession();
      await _requireCallSmsAuthorization(
        authorize,
        messageType: messageType,
        peerDeviceId: peerDeviceId,
        messageId: messageId,
      );
    }

    await check();
    final row = await _dao.pendingObservation(
      userId: _mailbox.userId,
      deviceId: _mailbox.deviceId,
      peerDeviceId: peerDeviceId,
      messageId: messageId,
      messageType: messageType,
    );
    if (row == null) return false;
    final local = await _keys.synchronize();
    final peer = await _keys.trustedPeerKey(peerDeviceId);
    if (local.recoveryRequired ||
        local.activeKeyVersion != row.senderKeyVersion ||
        peer.keyVersion != row.recipientKeyVersion) {
      throw const RelayMailboxException('KEY_VERSION_INVALID');
    }
    Future<void> checkExactRow() async {
      await check();
      final current = await _dao.pendingObservation(
        userId: _mailbox.userId,
        deviceId: _mailbox.deviceId,
        peerDeviceId: peerDeviceId,
        messageId: messageId,
        messageType: messageType,
      );
      if (current == null ||
          base64Encode(current.digest) != base64Encode(row.digest) ||
          current.acceptedAt?.millisecondsSinceEpoch !=
              row.acceptedAt?.millisecondsSinceEpoch ||
          current.expiresAt?.millisecondsSinceEpoch !=
              row.expiresAt?.millisecondsSinceEpoch ||
          _signed(current).encode() != _signed(row).encode()) {
        throw const RelayMailboxException('ENVELOPE_STATE_INVALID');
      }
      await check();
    }

    await checkExactRow();
    await _mailbox.send(_signed(row), beforeRequest: checkExactRow);
    await _dao.acknowledgeEnvelope(
      row.senderUserId,
      row.senderDeviceId,
      row.messageId,
    );
    return true;
  });

  /// A transport retry uses the exact durable envelope, not a new message ID.
  Future<int> flushOutbox({
    Map<String, CallSmsAuthorization> callSmsAuthorizations = const {},
  }) async {
    await _checkSession();
    final pending = await _dao.pendingEnvelopes(
      'outbox',
      userId: _mailbox.userId,
      deviceId: _mailbox.deviceId,
      excludedMessageType: syntheticTestMessageType,
    );
    var sent = 0;
    for (final row in pending) {
      if (row.messageType == RelayNotificationPayload.messageType ||
          _isObservationType(row.messageType) ||
          row.messageType == 'mirrorline.call.status.v1' ||
          row.messageType == 'mirrorline.call.info.v1') {
        continue;
      }
      final local = await _keys.synchronize();
      final peer = await _keys.trustedPeerKey(row.recipientDeviceId);
      if (local.recoveryRequired ||
          local.activeKeyVersion != row.senderKeyVersion ||
          peer.keyVersion != row.recipientKeyVersion) {
        throw const RelayMailboxException('KEY_VERSION_INVALID');
      }
      Future<void> check() async {
        await _checkSession();
        if (_requiresCallSmsAuthorization(row.messageType)) {
          await _requireCallSmsAuthorization(
            callSmsAuthorizations[row.messageId],
            messageType: row.messageType,
            peerDeviceId: row.recipientDeviceId,
            messageId: row.messageId,
          );
          await _checkSession();
          // Recheck after the asynchronous session read, immediately before
          // returning control to the mailbox request boundary.
          await _requireCallSmsAuthorization(
            callSmsAuthorizations[row.messageId],
            messageType: row.messageType,
            peerDeviceId: row.recipientDeviceId,
            messageId: row.messageId,
          );
        }
      }

      await check();
      await _mailbox.send(
        _signed(row),
        beforeRequest: _requiresCallSmsAuthorization(row.messageType)
            ? check
            : null,
      );
      await _dao.acknowledgeEnvelope(
        row.senderUserId,
        row.senderDeviceId,
        row.messageId,
      );
      sent++;
    }
    return sent;
  }

  /// Flush only envelopes authorised by the current foreground consent lease.
  Future<int> flushForegroundNotifications({
    required Map<String, Future<bool> Function()> guards,
  }) async {
    await _checkSession();
    final pending = await _dao.pendingEnvelopes(
      'outbox',
      userId: _mailbox.userId,
      deviceId: _mailbox.deviceId,
      messageType: RelayNotificationPayload.messageType,
    );
    var sent = 0;
    for (final row in pending) {
      final guard = guards[row.messageId];
      if (guard == null || !await guard()) continue;
      final local = await _keys.synchronize();
      final peer = await _keys.trustedPeerKey(row.recipientDeviceId);
      if (local.recoveryRequired ||
          local.activeKeyVersion != row.senderKeyVersion ||
          peer.keyVersion != row.recipientKeyVersion) {
        throw const RelayMailboxException('KEY_VERSION_INVALID');
      }
      Future<void> check() async {
        await _checkSession();
        if (!await guard()) {
          throw const RelayMailboxException('CONSENT_REQUIRED');
        }
      }

      await check();
      await _mailbox.send(_signed(row), beforeRequest: check);
      await _dao.acknowledgeEnvelope(
        row.senderUserId,
        row.senderDeviceId,
        row.messageId,
      );
      sent++;
    }
    return sent;
  }

  /// Commits authenticated notification data and replay evidence together.
  /// No OS notification is dispatched here: the persisted feed is the effect.
  Future<NotificationPullResult> pullForegroundNotifications({
    required Future<bool> Function(String senderDeviceId) allowSender,
    required NotificationEventDao notifications,
    required Future<void> Function() beforeOperation,
    String? initialCursor,
    Future<void> Function(String? cursor)? saveCursor,
  }) async {
    Future<void> check() async {
      await _checkSession();
      await beforeOperation();
    }

    await check();
    var cursor = initialCursor;
    var committed = 0;
    final seenCursors = <String>{?cursor};
    var pages = 0;
    do {
      if (++pages > 20) break;
      final page = await _mailbox.pull(cursor: cursor, beforeRequest: check);
      for (final message in page.envelopes) {
        final envelope = message.envelope;
        if (envelope.messageType != RelayNotificationPayload.messageType ||
            !message.receipt.expiresAt.isAfter(_clock())) {
          continue;
        }
        await check();
        if (!await allowSender(envelope.senderDeviceId)) continue;
        final row = _record(envelope, 'inbox', receipt: message.receipt);
        if (await _dao.completedReplay(row)) {
          await check();
          await _mailbox.acknowledge(
            message.receipt.envelopeId,
            beforeRequest: check,
          );
          continue;
        }
        final Uint8List plaintext;
        try {
          plaintext = await _keys.decryptFromPeer(envelope);
        } on KeyLifecycleException catch (error) {
          if (error.code == 'NETWORK_UNAVAILABLE' ||
              error.code.startsWith('AUTH_')) {
            rethrow;
          }
          continue;
        } on SecretBoxAuthenticationError {
          continue;
        } on FormatException {
          continue;
        }
        final RelayNotificationPayload payload;
        try {
          payload = RelayNotificationPayload.decode(plaintext);
          payload.validateAt(_clock());
        } on FormatException {
          // Do not acknowledge malformed product data, but continue the page.
          continue;
        }
        await check();
        await _rememberKeys(envelope);
        final stored = await _dao.storeEnvelope(row);
        if (stored == ReplayDisposition.conflict) continue;
        final event = NotificationEvent(
          id: row.messageId,
          nativeId: payload.nativeId,
          packageName: payload.packageName,
          appName: payload.appName,
          title: payload.title,
          text: payload.text,
          encrypted: '',
          timestamp: DateTime.fromMillisecondsSinceEpoch(payload.timestamp),
          createdAt: _clock(),
        );
        final encrypted = await notifications.encryptForStorage(event);
        await check();
        if (!await allowSender(envelope.senderDeviceId)) continue;
        await check();
        final result = await _dao.completeNotificationInbox(
          row,
          encrypted,
          beforeCommit: check,
        );
        if (result == ReplayDisposition.conflict) continue;
        if (result == ReplayDisposition.accepted) committed++;
        await check();
        await _mailbox.acknowledge(
          message.receipt.envelopeId,
          beforeRequest: check,
        );
      }
      cursor = page.nextCursor;
      if (cursor != null && !seenCursors.add(cursor)) {
        throw const RelayMailboxException('MAILBOX_CURSOR_INVALID');
      }
      await check();
      if (saveCursor != null) await saveCursor(cursor);
    } while (cursor != null);
    return NotificationPullResult(received: committed, hasMore: cursor != null);
  }

  /// Each call processes one bounded mailbox page. A stale cursor restarts
  /// the scan; a completed replay can ACK again without invoking the handler.
  Future<({int dispatched, int uncertain, int rejected})> pullNext(
    VerifiedRelayHandler dispatch,
  ) async {
    await _checkSession();
    await _dao.saveServerIdentity(_mailbox.userId, _mailbox.deviceId);
    var saved = await _dao.mailboxCursor(_mailbox.userId, _mailbox.deviceId);
    RelayMailboxPage page;
    try {
      page = await _mailbox.pull(cursor: saved?.cursor);
    } on RelayMailboxException catch (error) {
      if (error.code != 'MAILBOX_CURSOR_INVALID' || saved == null) rethrow;
      await _dao.clearMailboxCursor(_mailbox.userId, _mailbox.deviceId);
      saved = null;
      page = await _mailbox.pull();
    }
    var dispatched = 0;
    var uncertain = 0;
    var rejected = 0;
    for (final message in page.envelopes) {
      if (message.envelope.messageType == syntheticTestMessageType ||
          _requiresCallSmsAuthorization(message.envelope.messageType) ||
          message.envelope.messageType ==
              RelayNotificationPayload.messageType) {
        continue;
      }
      await _checkSession();
      if (!message.receipt.expiresAt.isAfter(_clock())) {
        rejected++;
        continue;
      }
      final row = _record(message.envelope, 'inbox', receipt: message.receipt);
      if (await _dao.completedReplay(row)) {
        await _checkSession();
        await _mailbox.acknowledge(message.receipt.envelopeId);
        continue;
      }
      final Uint8List plaintext;
      try {
        plaintext = await _keys.decryptFromPeer(message.envelope);
      } on KeyLifecycleException catch (error) {
        if (error.code == 'NETWORK_UNAVAILABLE' ||
            error.code.startsWith('AUTH_')) {
          rethrow;
        }
        rejected++;
        continue;
      }
      await _rememberKeys(message.envelope);
      final result = await _dao.storeEnvelope(row);
      if (result == ReplayDisposition.conflict) {
        rejected++;
        continue;
      }
      if (await _dao.completedReplay(row)) {
        await _checkSession();
        await _mailbox.acknowledge(message.receipt.envelopeId);
        continue;
      }
      await _checkSession();
      if (!await _dao.claimInboxDispatch(row)) {
        uncertain++;
        continue;
      }
      // An external platform action cannot be atomically committed with
      // SQLite. A failure after the durable claim is an uncertain outcome
      // requiring review, never an automatic second product dispatch.
      await _checkSession();
      try {
        await dispatch(row.messageId, row.messageType, plaintext);
      } catch (_) {
        uncertain++;
        continue;
      }
      await _dao.acknowledgeEnvelope(
        row.senderUserId,
        row.senderDeviceId,
        row.messageId,
      );
      dispatched++;
      await _checkSession();
      await _mailbox.acknowledge(message.receipt.envelopeId);
    }
    await _checkSession();
    final cursor = page.nextCursor;
    if (cursor == null) {
      await _dao.clearMailboxCursor(_mailbox.userId, _mailbox.deviceId);
    } else {
      await _dao.updateMailboxCursor(
        _mailbox.userId,
        _mailbox.deviceId,
        cursor,
        (saved?.sequence ?? 0) + 1,
      );
    }
    return (dispatched: dispatched, uncertain: uncertain, rejected: rejected);
  }

  Future<void> _checkSession() async {
    if (!await _sessionCurrent()) {
      throw const RelayMailboxException('AUTH_SESSION_EXPIRED');
    }
  }

  Future<void> _rememberKeys(SignedEnvelope envelope) async {
    for (final (device, version) in [
      (envelope.senderDeviceId, envelope.senderKeyVersion),
      (envelope.recipientDeviceId, envelope.recipientKeyVersion),
    ]) {
      final key = await _keys.publicKeyForPersistence(device, version);
      final signing = KeyRotationCrypto.decode(key.signingPublicKey, 32);
      final encryption = KeyRotationCrypto.decode(key.encryptionPublicKey, 32);
      await _dao.rememberTrustedKey(
        userId: _mailbox.userId,
        deviceId: device,
        version: version,
        signingPublicKey: Uint8List.fromList(signing),
        encryptionPublicKey: Uint8List.fromList(encryption),
        fingerprint: Uint8List.fromList(
          KeyRotationCrypto.decode(
            ProtocolCrypto.pairingKeyFingerprint(signing, encryption),
            32,
          ),
        ),
      );
    }
  }

  RelayEnvelopeRecord _record(
    SignedEnvelope envelope,
    String direction, {
    RelayReceipt? receipt,
  }) => RelayEnvelopeRecord(
    direction: direction,
    messageId: envelope.messageId,
    protocolVersion: envelope.protocolVersion,
    messageType: envelope.messageType,
    senderUserId: envelope.senderUserId,
    senderDeviceId: envelope.senderDeviceId,
    recipientUserId: envelope.recipientUserId,
    recipientDeviceId: envelope.recipientDeviceId,
    senderKeyVersion: envelope.senderKeyVersion,
    recipientKeyVersion: envelope.recipientKeyVersion,
    nonce: envelope.nonceBytes(),
    ciphertext: envelope.ciphertextBytes(),
    signature: envelope.signatureBytes(),
    digest: Uint8List.fromList(
      sha256.convert(utf8.encode(envelope.encode())).bytes,
    ),
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      envelope.createdAt,
      isUtc: true,
    ),
    acceptedAt: receipt?.acceptedAt,
    expiresAt: receipt?.expiresAt,
  );

  SignedEnvelope _signed(RelayEnvelopeRecord row) => SignedEnvelope(
    protocolVersion: row.protocolVersion,
    senderUserId: row.senderUserId,
    senderDeviceId: row.senderDeviceId,
    recipientUserId: row.recipientUserId,
    recipientDeviceId: row.recipientDeviceId,
    senderKeyVersion: row.senderKeyVersion,
    recipientKeyVersion: row.recipientKeyVersion,
    messageId: row.messageId,
    messageType: row.messageType,
    createdAt: row.createdAt.millisecondsSinceEpoch,
    nonce: base64Encode(row.nonce),
    ciphertext: base64Encode(row.ciphertext),
    signature: base64Encode(row.signature),
  );
}
