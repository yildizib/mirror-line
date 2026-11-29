package io.github.yildizib.mirrorline.server.sync

import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import io.github.yildizib.mirrorline.server.keys.KeyLifecycleFacade
import io.github.yildizib.mirrorline.server.keys.KeyLifecycleRepository
import io.github.yildizib.mirrorline.server.keys.KeyRotationProtocol
import io.github.yildizib.mirrorline.server.keys.RotationReason
import io.github.yildizib.mirrorline.server.shared.ApiException
import io.github.yildizib.mirrorline.server.shared.CorrelationIds
import io.github.yildizib.mirrorline.server.shared.FailureSecurityAuditService
import io.github.yildizib.mirrorline.server.shared.protocolv1.ProtocolCrypto
import io.github.yildizib.mirrorline.server.shared.protocolv1.ProtocolException
import io.github.yildizib.mirrorline.server.shared.protocolv1.SignedEnvelope
import org.springframework.http.HttpStatus
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.nio.charset.StandardCharsets.UTF_8
import java.security.MessageDigest
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID

/** Admission validates account, pairing and key policy before opaque persistence. */
@Service
class RelayAdmissionFacade(
    private val lifecycle: KeyLifecycleFacade,
    private val keys: KeyLifecycleRepository,
    private val envelopes: RelayEnvelopePersistenceRepository,
    private val failureAudit: FailureSecurityAuditService,
    private val cursors: MailboxCursor,
) {
    @Transactional
    fun pull(
        actor: AuthenticatedPrincipal,
        cursor: String?,
        limit: Int,
    ): RelayMailboxPage {
        if (limit !in 1..50) {
            reject(actor, "VALIDATION_FAILED", HttpStatus.BAD_REQUEST)
        }
        val sequence = cursors.decode(actor, cursor)
        requireActive(actor)
        val rows = envelopes.pull(actor.userId, actor.deviceId, sequence, limit + 1)
        val page = rows.take(limit)
        return RelayMailboxPage(page, if (rows.size > limit) cursors.encode(actor, page.last().sequence) else null)
    }

    @Transactional
    fun acknowledge(
        actor: AuthenticatedPrincipal,
        envelopeId: UUID,
    ) {
        requireActive(actor)
        if (envelopes.acknowledgeAndPurge(actor.userId, actor.deviceId, envelopeId) == 1) return
        when (envelopes.acknowledgementStatus(actor.userId, actor.deviceId, envelopeId)) {
            "ACKNOWLEDGED" -> return
            "EXPIRED" -> reject(actor, "ENVELOPE_EXPIRED", HttpStatus.CONFLICT)
            else -> reject(actor, "AUTH_FORBIDDEN", HttpStatus.FORBIDDEN)
        }
    }

    private fun requireActive(actor: AuthenticatedPrincipal) {
        lifecycle.advance(actor.userId)
        if (!envelopes.activeDevice(actor.userId, actor.deviceId)) {
            reject(actor, "AUTH_FORBIDDEN", HttpStatus.FORBIDDEN)
        }
    }

    @Transactional
    fun accept(
        actor: AuthenticatedPrincipal,
        encoded: String,
    ): RelayEnvelopeAcceptance {
        val envelope =
            try {
                SignedEnvelope.decode(encoded)
            } catch (_: ProtocolException) {
                reject(actor, "ENVELOPE_INVALID", HttpStatus.BAD_REQUEST)
            }
        if (envelope.senderUserId != actor.userId.toString() ||
            envelope.senderDeviceId != actor.deviceId.toString() ||
            envelope.recipientUserId != actor.userId.toString()
        ) {
            reject(actor, "AUTH_FORBIDDEN", HttpStatus.FORBIDDEN)
        }
        val recipient = canonicalUuid(actor, envelope.recipientDeviceId)
        val messageId = canonicalUuid(actor, envelope.messageId)
        if (!messageType.matches(envelope.messageType) || envelope.createdAt > MAX_SAFE_INTEGER) {
            reject(actor, "ENVELOPE_INVALID", HttpStatus.BAD_REQUEST)
        }

        // The shared account transaction lock also serializes pairing and
        // key lifecycle transitions while admission is being evaluated.
        requireActive(actor)
        val senderDevice = keys.device(actor.userId, actor.deviceId)
        val recipientDevice = keys.device(actor.userId, recipient)
        if (senderDevice?.status != "ACTIVE" ||
            recipientDevice?.status != "ACTIVE" ||
            !keys.paired(actor.userId, actor.deviceId, recipient)
        ) {
            reject(actor, "AUTH_FORBIDDEN", HttpStatus.FORBIDDEN)
        }
        val senderKey =
            keys.keys(actor.userId, actor.deviceId).find {
                it.keyVersion == envelope.senderKeyVersion && it.status == "ACTIVE"
            }
        val recipientKey =
            keys.keys(actor.userId, recipient).find {
                it.keyVersion == envelope.recipientKeyVersion && it.status == "ACTIVE"
            }
        if (senderKey == null ||
            recipientKey == null ||
            senderDevice.activeKeyVersion != envelope.senderKeyVersion ||
            recipientDevice.activeKeyVersion != envelope.recipientKeyVersion
        ) {
            reject(actor, "KEY_VERSION_UNSUPPORTED", HttpStatus.CONFLICT)
        }
        val recoveryPending =
            keys.rotations(actor.userId).any { rotation ->
                val owner = rotation.proposal.deviceId
                rotation.proposal.reason == RotationReason.EMERGENCY &&
                    rotation.state != "REVOKED" &&
                    owner in setOf(actor.deviceId, recipient) &&
                    keys.peers(rotation).any { peer ->
                        peer.deviceId == (if (owner == actor.deviceId) recipient else actor.deviceId) &&
                            !peer.waived &&
                            !peer.acknowledged
                    }
            }
        if (recoveryPending) reject(actor, "KEY_RECOVERY_REQUIRED", HttpStatus.CONFLICT)
        if (!ProtocolCrypto.verifyEnvelope(envelope, KeyRotationProtocol.decode(senderKey.signingPublicKey, 32))) {
            reject(actor, "ENVELOPE_SIGNATURE_INVALID", HttpStatus.BAD_REQUEST)
        }
        val accepted =
            try {
                envelopes.accept(
                    RelayEnvelopeInput(
                        actor.userId,
                        actor.deviceId,
                        actor.userId,
                        recipient,
                        messageId,
                        envelope.protocolVersion.toShort(),
                        envelope.messageType,
                        Instant.ofEpochMilli(envelope.createdAt).atOffset(ZoneOffset.UTC),
                        envelope.senderKeyVersion,
                        envelope.recipientKeyVersion,
                        envelope.nonceBytes(),
                        envelope.ciphertextBytes(),
                        envelope.authenticatedMetadataBytes(),
                        envelope.signatureBytes(),
                        MessageDigest.getInstance("SHA-256").digest(envelope.encode().toByteArray(UTF_8)),
                    ),
                )
            } catch (_: RelayReplayConflictException) {
                throw ApiException(HttpStatus.CONFLICT, "ENVELOPE_REPLAYED", "The envelope was rejected.")
            } catch (_: RelayEnvelopeExpiredException) {
                reject(actor, "ENVELOPE_EXPIRED", HttpStatus.CONFLICT)
            }
        if (accepted.expired) {
            reject(actor, "ENVELOPE_EXPIRED", HttpStatus.CONFLICT)
        }
        return accepted
    }

    private fun canonicalUuid(
        actor: AuthenticatedPrincipal,
        value: String,
    ): UUID =
        runCatching { UUID.fromString(value) }
            .getOrNull()
            ?.takeIf { it.toString() == value }
            ?: reject(actor, "ENVELOPE_INVALID", HttpStatus.BAD_REQUEST)

    private fun reject(
        actor: AuthenticatedPrincipal,
        code: String,
        status: HttpStatus,
    ): Nothing {
        failureAudit.append(
            "RELAY_REJECTED",
            "DENIED",
            actor.userId,
            actor.deviceId,
            correlationId = CorrelationIds.current(),
            failureCode = "RELAY_POLICY_REJECTED",
        )
        throw ApiException(status, code, "The envelope was rejected.")
    }

    private companion object {
        const val MAX_SAFE_INTEGER = 9_007_199_254_740_991L
        val messageType = Regex("[a-z][a-z0-9._-]{0,63}")
    }
}
