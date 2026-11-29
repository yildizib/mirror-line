package io.github.yildizib.mirrorline.server.keys

import com.fasterxml.jackson.databind.ObjectMapper
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Repository
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.util.UUID

data class LifecycleKey(
    val keyVersion: Int,
    val status: String,
    val signingPublicKey: String,
    val encryptionPublicKey: String,
    val activatedAt: OffsetDateTime?,
    val verificationEndsAt: OffsetDateTime?,
)

data class LifecycleDevice(
    val userId: UUID,
    val deviceId: UUID,
    val status: String,
    val activeKeyVersion: Int,
)

data class RotationRecord(
    val proposal: RotationProposal,
    val state: String,
    val requestedAt: OffsetDateTime,
    val activationDeadline: OffsetDateTime,
    val activatedAt: OffsetDateTime?,
    val overlapEndsAt: OffsetDateTime?,
    val oldSignature: String,
    val newSignature: String,
)

data class RequiredPeer(
    val deviceId: UUID,
    val acknowledged: Boolean,
    val waived: Boolean,
)

@Repository
class KeyLifecycleRepository(
    private val jdbc: JdbcTemplate,
    private val mapper: ObjectMapper,
) {
    fun lockRotationId(id: UUID) {
        jdbc.query("SELECT pg_advisory_xact_lock(hashtextextended(?,0))", { _ -> }, "key-rotation:$id")
    }

    fun rotationIdExists(id: UUID): Boolean =
        jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM key_rotations WHERE rotation_id=?)", Boolean::class.java, id)!!

    /** Account before devices: serializes simultaneous peer rotations and membership snapshots. */
    fun lockAccount(userId: UUID) {
        // Share pairing's account advisory lock. NO KEY UPDATE keeps audit and
        // pairing FK checks from deadlocking while still serializing mutations.
        jdbc.query("SELECT pg_advisory_xact_lock(hashtextextended(?,0))", { _ -> }, userId.toString())
        jdbc.query("SELECT user_id FROM users WHERE user_id=? FOR NO KEY UPDATE", { _ -> }, userId)
        jdbc.query("SELECT device_id FROM devices WHERE user_id=? ORDER BY device_id FOR NO KEY UPDATE", { _ -> }, userId)
    }

    fun device(
        userId: UUID,
        deviceId: UUID,
    ): LifecycleDevice? =
        jdbc
            .query(
                "SELECT status::text,active_key_version FROM devices WHERE user_id=? AND device_id=?",
                { r, _ -> LifecycleDevice(userId, deviceId, r.getString(1), r.getInt(2)) },
                userId,
                deviceId,
            ).firstOrNull()

    fun keys(
        userId: UUID,
        deviceId: UUID,
    ): List<LifecycleKey> =
        jdbc.query(
            """SELECT key_version,status::text,signing_public_key,encryption_public_key,activated_at,
            retiring_at + INTERVAL '14 days' AS verification_ends_at
            FROM device_key_versions WHERE user_id=? AND device_id=? ORDER BY key_version""",
            { r, _ ->
                LifecycleKey(
                    r.getInt(1),
                    r.getString(2),
                    KeyRotationProtocol.encode(r.getBytes(3)),
                    KeyRotationProtocol.encode(r.getBytes(4)),
                    utc(r.getObject(5, OffsetDateTime::class.java)),
                    utc(r.getObject(6, OffsetDateTime::class.java)),
                )
            },
            userId,
            deviceId,
        )

    fun paired(
        userId: UUID,
        first: UUID,
        second: UUID,
    ): Boolean =
        jdbc.queryForObject(
            """SELECT EXISTS(SELECT 1 FROM pairings WHERE main_user_id=? AND status='ACTIVE'
            AND ((main_device_id=? AND source_device_id=?) OR (main_device_id=? AND source_device_id=?)))""",
            Boolean::class.java,
            userId,
            first,
            second,
            second,
            first,
        )!!

    fun rotations(userId: UUID): List<RotationRecord> =
        jdbc.query(
            """SELECT * FROM key_rotations WHERE user_id=? AND proposal IS NOT NULL ORDER BY requested_at""",
            { r, _ ->
                RotationRecord(
                    mapper.readValue(r.getString("proposal"), RotationProposal::class.java),
                    r.getString("state"),
                    utc(r.getObject("requested_at", OffsetDateTime::class.java))!!,
                    utc(r.getObject("activation_deadline", OffsetDateTime::class.java))!!,
                    utc(r.getObject("activated_at", OffsetDateTime::class.java)),
                    utc(r.getObject("overlap_ends_at", OffsetDateTime::class.java)),
                    KeyRotationProtocol.encode(r.getBytes("old_signature")),
                    KeyRotationProtocol.encode(r.getBytes("new_signature")),
                )
            },
            userId,
        )

    fun peers(record: RotationRecord): List<RequiredPeer> =
        jdbc.query(
            """SELECT p.peer_device_id,
            EXISTS(SELECT 1 FROM key_rotation_acks a WHERE a.rotation_id=p.rotation_id
                AND a.peer_device_id=p.peer_device_id) AS acknowledged,
            (d.status<>'ACTIVE' OR NOT EXISTS(
                SELECT 1 FROM pairings x WHERE x.status='ACTIVE' AND x.main_user_id=p.peer_user_id
                AND ((x.main_device_id=? AND x.source_device_id=p.peer_device_id)
                  OR (x.source_device_id=? AND x.main_device_id=p.peer_device_id)))) AS waived
            FROM key_rotation_required_peers p JOIN devices d
                ON d.user_id=p.peer_user_id AND d.device_id=p.peer_device_id
            WHERE p.rotation_id=? ORDER BY p.peer_device_id""",
            { r, _ -> RequiredPeer(r.getObject(1, UUID::class.java), r.getBoolean(2), r.getBoolean(3)) },
            record.proposal.deviceId,
            record.proposal.deviceId,
            record.proposal.rotationId,
        )

    fun insert(
        request: RotationRequest,
        now: OffsetDateTime,
    ) {
        val p = request.proposal
        val digest = KeyRotationProtocol.hash(p.bytes())
        jdbc.update(
            """INSERT INTO device_key_versions(user_id,device_id,key_version,previous_key_version,
            signing_public_key,encryption_public_key,certificate_binding_material,key_fingerprint,created_at)
            VALUES (?,?,?,?,?,?,?,?,?)""",
            p.userId,
            p.deviceId,
            p.nextKeyVersion,
            p.previousKeyVersion,
            KeyRotationProtocol.decode(p.signingPublicKey, 32),
            KeyRotationProtocol.decode(p.encryptionPublicKey, 32),
            digest,
            KeyRotationProtocol.encode(digest),
            now,
        )
        jdbc.update(
            """INSERT INTO key_rotations(rotation_id,user_id,device_id,previous_key_version,next_key_version,
            reason,requested_at,activation_deadline,proposal,proposal_digest,old_signature,new_signature)
            VALUES (?,?,?,?,?,CAST(? AS key_rotation_reason),?,?,CAST(? AS jsonb),?,?,?)""",
            p.rotationId,
            p.userId,
            p.deviceId,
            p.previousKeyVersion,
            p.nextKeyVersion,
            p.reason.name,
            now,
            now.plusHours(24),
            mapper.writeValueAsString(p),
            digest,
            KeyRotationProtocol.decode(request.oldSignature, 64),
            KeyRotationProtocol.decode(request.newSignature, 64),
        )
        jdbc.update(
            """INSERT INTO key_rotation_required_peers(rotation_id,peer_user_id,peer_device_id)
            SELECT ?,d.user_id,d.device_id FROM devices d WHERE d.user_id=? AND d.status='ACTIVE'
            AND d.device_id<>? AND EXISTS(SELECT 1 FROM pairings p WHERE p.status='ACTIVE' AND p.main_user_id=d.user_id
            AND ((p.main_device_id=? AND p.source_device_id=d.device_id)
              OR (p.source_device_id=? AND p.main_device_id=d.device_id)))""",
            p.rotationId,
            p.userId,
            p.deviceId,
            p.deviceId,
            p.deviceId,
        )
    }

    fun acknowledge(
        record: RotationRecord,
        peerId: UUID,
        ack: RotationAcknowledgement,
        now: OffsetDateTime,
    ): Boolean =
        jdbc.update(
            """INSERT INTO key_rotation_acks(rotation_id,peer_user_id,peer_device_id,acknowledged_key_version,
            acknowledged_at,peer_key_version,proof_signature,trust_confirmed) VALUES (?,?,?,?,?,?,?,?)
            ON CONFLICT DO NOTHING""",
            record.proposal.rotationId,
            record.proposal.userId,
            peerId,
            ack.nextKeyVersion,
            now,
            ack.peerKeyVersion,
            KeyRotationProtocol.decode(ack.signature, 64),
            ack.trustConfirmed,
        ) == 1

    fun revokeOld(
        p: RotationProposal,
        now: OffsetDateTime,
    ) {
        jdbc.update(
            """UPDATE device_key_versions SET status='REVOKED',revoked_at=?
            WHERE user_id=? AND device_id=? AND key_version<? AND status<>'REVOKED'""",
            now,
            p.userId,
            p.deviceId,
            p.nextKeyVersion,
        )
    }

    fun activate(
        record: RotationRecord,
        at: OffsetDateTime,
    ) {
        val p = record.proposal
        jdbc.update(
            """UPDATE device_key_versions SET status='RETIRING',retiring_at=?
            WHERE user_id=? AND device_id=? AND key_version=? AND status='ACTIVE'""",
            at,
            p.userId,
            p.deviceId,
            p.previousKeyVersion,
        )
        jdbc.update(
            """UPDATE device_key_versions SET status='ACTIVE',activated_at=?
            WHERE user_id=? AND device_id=? AND key_version=? AND status='PENDING'""",
            at,
            p.userId,
            p.deviceId,
            p.nextKeyVersion,
        )
        jdbc.update(
            "UPDATE devices SET active_key_version=? WHERE user_id=? AND device_id=? AND status='ACTIVE'",
            p.nextKeyVersion,
            p.userId,
            p.deviceId,
        )
        jdbc.update(
            "UPDATE key_rotations SET state='ACTIVE',activated_at=?,overlap_ends_at=? WHERE rotation_id=?",
            at,
            at.plusDays(14),
            p.rotationId,
        )
    }

    fun finish(
        record: RotationRecord,
        now: OffsetDateTime,
    ) {
        val p = record.proposal
        jdbc.update(
            """UPDATE device_key_versions SET status='RETIRED',retired_at=?
            WHERE user_id=? AND device_id=? AND key_version=? AND status='RETIRING'""",
            record.overlapEndsAt,
            p.userId,
            p.deviceId,
            p.previousKeyVersion,
        )
        jdbc.update("UPDATE key_rotations SET state='COMPLETED',completed_at=? WHERE rotation_id=?", now, p.rotationId)
    }

    fun revoke(
        record: RotationRecord,
        now: OffsetDateTime,
    ) {
        val p = record.proposal
        jdbc.update(
            "UPDATE device_key_versions SET status='REVOKED',revoked_at=? WHERE user_id=? AND device_id=? AND status<>'REVOKED'",
            now,
            p.userId,
            p.deviceId,
        )
        jdbc.update("UPDATE key_rotations SET state='REVOKED',revoked_at=? WHERE rotation_id=?", now, p.rotationId)
    }

    fun pendingAccounts(): List<UUID> =
        jdbc.queryForList(
            "SELECT DISTINCT user_id FROM key_rotations WHERE proposal IS NOT NULL AND state IN ('PENDING','ACTIVE')",
            UUID::class.java,
        )

    private fun utc(value: OffsetDateTime?): OffsetDateTime? = value?.withOffsetSameInstant(ZoneOffset.UTC)
}
