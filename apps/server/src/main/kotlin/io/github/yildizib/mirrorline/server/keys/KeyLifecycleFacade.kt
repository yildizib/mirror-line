package io.github.yildizib.mirrorline.server.keys

import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import io.github.yildizib.mirrorline.server.shared.ApiException
import io.github.yildizib.mirrorline.server.shared.SecurityAuditPersistenceRepository
import org.springframework.http.HttpStatus
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.time.OffsetDateTime
import java.util.UUID

data class RotationView(
    val rotation: RotationRecord,
    val requiredPeers: List<RequiredPeer>,
)

data class KeyLifecycleView(
    val userId: UUID,
    val deviceId: UUID,
    val activeKeyVersion: Int,
    val rotationDueAt: OffsetDateTime?,
    val keys: List<LifecycleKey>,
    val rotations: List<RotationView>,
    val recoveryRequired: Boolean,
)

@Service
class KeyLifecycleFacade(
    private val repository: KeyLifecycleRepository,
    private val audit: SecurityAuditPersistenceRepository,
    private val keyLifecycleClock: Clock,
) {
    @Transactional(noRollbackFor = [ApiException::class])
    fun propose(
        actor: AuthenticatedPrincipal,
        request: RotationRequest,
    ): RotationView {
        val p = request.proposal
        if (p.userId != actor.userId || p.deviceId != actor.deviceId) reject(actor, "AUTH_FORBIDDEN")
        if (p.protocolVersion != 1 ||
            p.rotationId.version() != 4 ||
            p.previousKeyVersion < 1 ||
            p.nextKeyVersion.toLong() != p.previousKeyVersion.toLong() + 1
        ) {
            KeyRotationProtocol.invalid()
        }
        val signing = KeyRotationProtocol.decode(p.signingPublicKey, 32)
        val encryption = KeyRotationProtocol.decode(p.encryptionPublicKey, 32)
        val oldSignature = KeyRotationProtocol.decode(request.oldSignature, 64)
        val newSignature = KeyRotationProtocol.decode(request.newSignature, 64)
        repository.lockRotationId(p.rotationId)
        repository.lockAccount(actor.userId)
        active(actor)
        advanceLocked(actor.userId)
        val device = active(actor)
        repository.rotations(actor.userId).find { it.proposal.rotationId == p.rotationId }?.let {
            if (it.proposal != p || it.oldSignature != request.oldSignature || it.newSignature != request.newSignature) {
                reject(actor, "KEY_ROTATION_CONFLICT")
            }
            return view(it)
        }
        if (repository.rotationIdExists(p.rotationId)) reject(actor, "KEY_ROTATION_CONFLICT")
        val keys = repository.keys(actor.userId, actor.deviceId)
        val old = keys.find { it.keyVersion == p.previousKeyVersion && it.status == "ACTIVE" }
        if (old == null || device.activeKeyVersion != p.previousKeyVersion || keys.last().keyVersion >= p.nextKeyVersion) {
            reject(actor, "KEY_VERSION_INVALID")
        }
        if (repository.rotations(actor.userId).any { it.proposal.deviceId == actor.deviceId && it.state == "PENDING" }) {
            reject(actor, "KEY_ROTATION_CONFLICT")
        }
        if (old.signingPublicKey == p.signingPublicKey ||
            old.encryptionPublicKey == p.encryptionPublicKey ||
            signing.all { it == 0.toByte() } ||
            !KeyRotationProtocol.validAgreementKey(encryption)
        ) {
            KeyRotationProtocol.invalid()
        }
        if (p.reason == RotationReason.SCHEDULED && requireNotNull(old.activatedAt).plusDays(90).isAfter(now())) {
            reject(actor, "KEY_ROTATION_NOT_DUE")
        }
        if (!KeyRotationProtocol.verify(KeyRotationProtocol.decode(old.signingPublicKey, 32), p.bytes(), oldSignature) ||
            !KeyRotationProtocol.verify(signing, p.bytes(), newSignature)
        ) {
            reject(actor, "KEY_CONTINUITY_INVALID")
        }
        repository.insert(request, now())
        event("KEY_ROTATION_STARTED", p)
        if (p.reason == RotationReason.EMERGENCY) {
            repository.revokeOld(p, now())
            event("KEY_ROTATION_EMERGENCY", p)
            event("KEY_ROTATION_RECOVERY_REQUIRED", p)
        }
        advanceLocked(actor.userId)
        return view(record(actor.userId, p.rotationId))
    }

    @Transactional(noRollbackFor = [ApiException::class])
    fun acknowledge(
        actor: AuthenticatedPrincipal,
        id: UUID,
        ack: RotationAcknowledgement,
    ): RotationView {
        repository.lockAccount(actor.userId)
        active(actor)
        advanceLocked(actor.userId)
        val record = record(actor.userId, id)
        val peer =
            repository.peers(record).find { it.deviceId == actor.deviceId && !it.waived }
                ?: reject(actor, "KEY_ACK_NOT_REQUIRED")
        if (record.state !in setOf("PENDING", "ACTIVE", "COMPLETED") ||
            ack.nextKeyVersion != record.proposal.nextKeyVersion
        ) {
            reject(actor, "KEY_VERSION_INVALID")
        }
        // Late acknowledgements authenticate only this transcript, never a later version.
        val current =
            repository.keys(actor.userId, actor.deviceId).find {
                it.keyVersion == ack.peerKeyVersion && it.status == "ACTIVE"
            } ?: reject(actor, "KEY_VERSION_INVALID")
        if (record.proposal.reason == RotationReason.EMERGENCY && !ack.trustConfirmed) {
            reject(actor, "KEY_RECOVERY_REQUIRED")
        }
        if (!KeyRotationProtocol.verify(
                KeyRotationProtocol.decode(current.signingPublicKey, 32),
                KeyRotationProtocol.acknowledgementBytes(record.proposal, actor.deviceId, ack),
                KeyRotationProtocol.decode(ack.signature, 64),
            )
        ) {
            reject(actor, "KEY_ACK_INVALID")
        }
        if (!peer.acknowledged && repository.acknowledge(record, actor.deviceId, ack, now())) {
            audit.append("KEY_ROTATION_ACKNOWLEDGED", "SUCCESS", actor.userId, actor.deviceId, correlationId = id)
            if (record.proposal.reason == RotationReason.EMERGENCY && ack.trustConfirmed) {
                audit.append("KEY_ROTATION_RECOVERY_CONFIRMED", "SUCCESS", actor.userId, actor.deviceId, correlationId = id)
            }
        }
        advanceLocked(actor.userId)
        return view(record(actor.userId, id))
    }

    @Transactional(noRollbackFor = [ApiException::class])
    fun status(
        actor: AuthenticatedPrincipal,
        id: UUID,
    ): RotationView {
        repository.lockAccount(actor.userId)
        active(actor)
        advanceLocked(actor.userId)
        val record = record(actor.userId, id)
        if (record.proposal.deviceId != actor.deviceId &&
            repository.peers(record).none { it.deviceId == actor.deviceId && !it.waived }
        ) {
            reject(actor, "KEY_ROTATION_NOT_FOUND", HttpStatus.NOT_FOUND)
        }
        return view(record)
    }

    @Transactional(noRollbackFor = [ApiException::class])
    fun keys(
        actor: AuthenticatedPrincipal,
        deviceId: UUID = actor.deviceId,
    ): KeyLifecycleView {
        repository.lockAccount(actor.userId)
        active(actor)
        advanceLocked(actor.userId)
        val device = repository.device(actor.userId, deviceId)
        if (device == null ||
            device.status != "ACTIVE" ||
            (deviceId != actor.deviceId && !repository.paired(actor.userId, actor.deviceId, deviceId))
        ) {
            reject(actor, "DEVICE_NOT_FOUND", HttpStatus.NOT_FOUND)
        }
        val keys = repository.keys(actor.userId, deviceId)
        val rotations = repository.rotations(actor.userId).filter { it.proposal.deviceId == deviceId }.map(::view)
        val activeKey = keys.find { it.status == "ACTIVE" }
        val recovery =
            rotations.any { r ->
                r.rotation.proposal.reason == RotationReason.EMERGENCY &&
                    r.rotation.state != "REVOKED" &&
                    r.requiredPeers.any { !it.waived && !it.acknowledged && (deviceId == actor.deviceId || it.deviceId == actor.deviceId) }
            }
        return KeyLifecycleView(
            actor.userId,
            deviceId,
            device.activeKeyVersion,
            activeKey?.activatedAt?.plusDays(90),
            keys,
            rotations,
            recovery,
        )
    }

    /** Called by the scheduler, and by reads/writes to enforce boundaries even after downtime. */
    @Transactional
    fun advance(userId: UUID) {
        repository.lockAccount(userId)
        advanceLocked(userId)
    }

    private fun advanceLocked(userId: UUID) {
        val now = now()
        for (initial in repository.rotations(userId)) {
            var record = initial
            if (record.state !in setOf("PENDING", "ACTIVE")) continue
            if (repository.device(userId, record.proposal.deviceId)?.status != "ACTIVE") {
                repository.revoke(record, now)
                event("KEY_ROTATION_RECOVERY_REQUIRED", record.proposal)
                continue
            }
            if (record.state == "PENDING") {
                val peers = repository.peers(record)
                if (!record.activationDeadline.isAfter(now) || peers.all { it.acknowledged || it.waived }) {
                    // A late-running worker never extends the security overlap.
                    val at = if (now.isAfter(record.activationDeadline)) record.activationDeadline else now
                    repository.activate(record, at)
                    event("KEY_ROTATION_ACTIVATED", record.proposal)
                    record = record.copy(state = "ACTIVE", activatedAt = at, overlapEndsAt = at.plusDays(14))
                }
            }
            if (record.state == "ACTIVE" && !requireNotNull(record.overlapEndsAt).isAfter(now)) {
                repository.finish(record, now)
                event("KEY_ROTATION_OVERLAP_ENDED", record.proposal)
            }
        }
    }

    private fun active(actor: AuthenticatedPrincipal): LifecycleDevice =
        repository.device(actor.userId, actor.deviceId)?.takeIf { it.status == "ACTIVE" }
            ?: reject(actor, "DEVICE_REVOKED")

    private fun record(
        userId: UUID,
        id: UUID,
    ): RotationRecord =
        repository.rotations(userId).find { it.proposal.rotationId == id }
            ?: throw ApiException(HttpStatus.NOT_FOUND, "KEY_ROTATION_NOT_FOUND", "Rotation was not found.")

    private fun view(record: RotationRecord) = RotationView(record, repository.peers(record))

    private fun event(
        type: String,
        p: RotationProposal,
    ) {
        audit.append(type, "SUCCESS", p.userId, p.deviceId, correlationId = p.rotationId)
    }

    private fun reject(
        actor: AuthenticatedPrincipal,
        code: String,
        status: HttpStatus = HttpStatus.CONFLICT,
    ): Nothing {
        // Keep rejection evidence in this transaction: REQUIRES_NEW would wait on
        // our device FK locks. API rejections deliberately commit only safe transitions.
        audit.append("KEY_ROTATION_REJECTED", "DENIED", actor.userId, actor.deviceId, failureCode = code)
        throw ApiException(status, code, "Key lifecycle request was rejected.")
    }

    private fun now(): OffsetDateTime = OffsetDateTime.now(keyLifecycleClock)
}
