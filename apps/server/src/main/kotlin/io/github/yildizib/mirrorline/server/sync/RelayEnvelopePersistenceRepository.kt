package io.github.yildizib.mirrorline.server.sync

import com.fasterxml.jackson.annotation.JsonIgnore
import io.github.yildizib.mirrorline.server.push.PushWakeRepository
import io.github.yildizib.mirrorline.server.shared.CorrelationIds
import io.github.yildizib.mirrorline.server.shared.FailureSecurityAuditService
import io.github.yildizib.mirrorline.server.shared.SecurityAuditPersistenceRepository
import io.github.yildizib.mirrorline.server.shared.protocolv1.SignedEnvelope
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Repository
import org.springframework.transaction.annotation.Transactional
import java.sql.ResultSet
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.util.Base64
import java.util.UUID

/** Persists opaque relay envelopes and removes payload bytes after a recipient acknowledgement. */
@Repository
class RelayEnvelopePersistenceRepository(
    private val jdbcTemplate: JdbcTemplate,
    private val audit: SecurityAuditPersistenceRepository,
    private val failureAudit: FailureSecurityAuditService,
    private val push: PushWakeRepository,
) {
    @Transactional
    fun accept(input: RelayEnvelopeInput): RelayEnvelopeAcceptance {
        try {
            return acceptEnvelope(input).also {
                if (!it.idempotent) {
                    push.enqueue(input.recipientUserId, input.recipientDeviceId)
                    audit.append(
                        "RELAY_ACCEPTED",
                        "SUCCESS",
                        input.senderUserId,
                        input.senderDeviceId,
                        correlationId = CorrelationIds.current(),
                    )
                }
            }
        } catch (exception: DataIntegrityViolationException) {
            failureAudit.append(
                "RELAY_REJECTED",
                "DENIED",
                input.senderUserId,
                input.senderDeviceId,
                correlationId = CorrelationIds.current(),
                failureCode = "RELAY_POLICY_REJECTED",
            )
            throw exception
        }
    }

    private fun acceptEnvelope(input: RelayEnvelopeInput): RelayEnvelopeAcceptance {
        val inserted =
            jdbcTemplate
                .query(
                    """
                    INSERT INTO relay_envelopes (
                        sender_user_id,
                        sender_device_id,
                        recipient_user_id,
                        recipient_device_id,
                        message_id,
                        protocol_version,
                        message_type,
                        client_created_at,
                        sender_key_version,
                        recipient_key_version,
                        nonce,
                        ciphertext,
                        associated_data,
                        signature,
                        envelope_digest
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (sender_user_id, sender_device_id, message_id) DO NOTHING
                    RETURNING envelope_id, server_accepted_at, expires_at, expires_at <= statement_timestamp() AS expired
                    """.trimIndent(),
                    { resultSet, _ -> acceptance(resultSet, false) },
                    input.senderUserId,
                    input.senderDeviceId,
                    input.recipientUserId,
                    input.recipientDeviceId,
                    input.messageId,
                    input.protocolVersion,
                    input.messageType,
                    input.clientCreatedAt,
                    input.senderKeyVersion,
                    input.recipientKeyVersion,
                    input.nonce,
                    input.ciphertext,
                    input.associatedData,
                    input.signature,
                    input.envelopeDigest,
                ).singleOrNull()

        if (inserted != null) {
            reserveReplay(input, inserted)
            return inserted
        }
        val existing =
            jdbcTemplate
                .query(
                    """
                    SELECT envelope_id, envelope_digest, server_accepted_at, expires_at,
                        expires_at <= statement_timestamp() AS expired
                    FROM relay_envelopes
                    WHERE sender_user_id = ?
                      AND sender_device_id = ?
                      AND message_id = ?
                    """.trimIndent(),
                    { resultSet, _ -> acceptance(resultSet, true) to resultSet.getBytes("envelope_digest") },
                    input.senderUserId,
                    input.senderDeviceId,
                    input.messageId,
                ).singleOrNull() ?: throw RelayEnvelopeExpiredException()
        if (!existing.second.contentEquals(input.envelopeDigest)) {
            failureAudit.append(
                "RELAY_REJECTED",
                "DENIED",
                input.senderUserId,
                input.senderDeviceId,
                correlationId = CorrelationIds.current(),
                failureCode = "REPLAY_CONFLICT",
            )
            throw RelayReplayConflictException()
        }
        return existing.first
    }

    private fun reserveReplay(
        input: RelayEnvelopeInput,
        receipt: RelayEnvelopeAcceptance,
    ) {
        val inserted =
            jdbcTemplate.update(
                """
                INSERT INTO relay_replay_tombstones
                    (sender_user_id,sender_device_id,message_id,envelope_digest,retained_until)
                VALUES (?,?,?,?,?)
                ON CONFLICT (sender_user_id,sender_device_id,message_id) DO NOTHING
                """.trimIndent(),
                input.senderUserId,
                input.senderDeviceId,
                input.messageId,
                input.envelopeDigest,
                receipt.acceptedAt.plusHours(192),
            )
        if (inserted == 1) return
        // A replay whose mailbox row has been physically removed must not
        // create a fresh acceptance window while its digest is retained.
        val digest =
            jdbcTemplate
                .query(
                    "SELECT envelope_digest FROM relay_replay_tombstones WHERE sender_user_id=? AND sender_device_id=? AND message_id=?",
                    { row, _ -> row.getBytes(1) },
                    input.senderUserId,
                    input.senderDeviceId,
                    input.messageId,
                ).singleOrNull() ?: throw RelayEnvelopeExpiredException()
        if (!input.envelopeDigest.contentEquals(digest)) {
            failureAudit.append(
                "RELAY_REJECTED",
                "DENIED",
                input.senderUserId,
                input.senderDeviceId,
                correlationId = CorrelationIds.current(),
                failureCode = "REPLAY_CONFLICT",
            )
            throw RelayReplayConflictException()
        }
        throw RelayEnvelopeExpiredException()
    }

    private fun acceptance(
        row: ResultSet,
        idempotent: Boolean,
    ): RelayEnvelopeAcceptance =
        RelayEnvelopeAcceptance(
            row.getObject("envelope_id", UUID::class.java),
            idempotent = idempotent,
            acceptedAt = row.getObject("server_accepted_at", OffsetDateTime::class.java).withOffsetSameInstant(ZoneOffset.UTC),
            expiresAt = row.getObject("expires_at", OffsetDateTime::class.java).withOffsetSameInstant(ZoneOffset.UTC),
            expired = row.getBoolean("expired"),
        )

    fun acknowledgeAndPurge(
        recipientUserId: UUID,
        recipientDeviceId: UUID,
        envelopeId: UUID,
    ): Int =
        jdbcTemplate.update(
            """
            UPDATE relay_envelopes
            SET status = 'ACKNOWLEDGED',
                acknowledged_at = statement_timestamp(),
                payload_purged_at = statement_timestamp(),
                nonce = NULL,
                ciphertext = NULL,
                associated_data = NULL,
                signature = NULL
            WHERE envelope_id = ?
              AND recipient_user_id = ?
              AND recipient_device_id = ?
              AND status IN ('PENDING', 'DELIVERED')
              AND expires_at > statement_timestamp()
              AND payload_purged_at IS NULL
            """.trimIndent(),
            envelopeId,
            recipientUserId,
            recipientDeviceId,
        )

    /** Only currently authorized, unexpired opaque payloads enter a page. */
    fun activeDevice(
        userId: UUID,
        deviceId: UUID,
    ): Boolean =
        jdbcTemplate.queryForObject(
            """SELECT EXISTS(SELECT 1 FROM devices d JOIN users u ON u.user_id = d.user_id
                WHERE d.user_id = ? AND d.device_id = ? AND d.status = 'ACTIVE' AND u.status = 'ACTIVE')""",
            Boolean::class.java,
            userId,
            deviceId,
        )!!

    fun pull(
        userId: UUID,
        deviceId: UUID,
        afterSequence: Long,
        limit: Int,
    ): List<RelayMailboxRow> =
        jdbcTemplate.query(
            """
            SELECT e.*
            FROM relay_envelopes e
            JOIN users u ON u.user_id = e.recipient_user_id AND u.status = 'ACTIVE'
            JOIN devices s ON s.user_id = e.sender_user_id AND s.device_id = e.sender_device_id
                AND s.status = 'ACTIVE'
            JOIN devices d ON d.user_id = e.recipient_user_id AND d.device_id = e.recipient_device_id
                AND d.status = 'ACTIVE'
            JOIN device_key_versions sk ON sk.user_id = s.user_id AND sk.device_id = s.device_id
                AND sk.key_version = e.sender_key_version
            JOIN device_key_versions rk ON rk.user_id = d.user_id AND rk.device_id = d.device_id
                AND rk.key_version = e.recipient_key_version
            WHERE e.recipient_user_id = ? AND e.recipient_device_id = ?
              AND e.sender_user_id = e.recipient_user_id
              AND e.mailbox_sequence > ?
              AND e.status IN ('PENDING', 'DELIVERED') AND e.payload_purged_at IS NULL
              AND e.expires_at > statement_timestamp()
              AND (sk.status = 'ACTIVE' OR (sk.status = 'RETIRING'
                  AND sk.retiring_at + INTERVAL '336 hours' > statement_timestamp()))
              AND (rk.status = 'ACTIVE' OR (rk.status = 'RETIRING'
                  AND rk.retiring_at + INTERVAL '336 hours' > statement_timestamp()))
              AND EXISTS (
                  SELECT 1 FROM pairings p WHERE p.main_user_id = e.recipient_user_id AND p.status = 'ACTIVE'
                    AND ((p.main_device_id = e.sender_device_id AND p.source_device_id = e.recipient_device_id)
                      OR (p.source_device_id = e.sender_device_id AND p.main_device_id = e.recipient_device_id))
              )
              AND NOT EXISTS (
                  SELECT 1 FROM key_rotations r JOIN key_rotation_required_peers p ON p.rotation_id = r.rotation_id
                  WHERE r.user_id = e.recipient_user_id AND r.reason = 'EMERGENCY' AND r.state <> 'REVOKED'
                    AND ((r.device_id = e.sender_device_id AND p.peer_device_id = e.recipient_device_id)
                      OR (r.device_id = e.recipient_device_id AND p.peer_device_id = e.sender_device_id))
                    AND NOT EXISTS (
                        SELECT 1 FROM key_rotation_acks a WHERE a.rotation_id = r.rotation_id
                          AND a.peer_user_id = p.peer_user_id AND a.peer_device_id = p.peer_device_id
                          AND a.trust_confirmed
                    )
              )
            ORDER BY e.mailbox_sequence LIMIT ?
            """.trimIndent(),
            { row, _ ->
                RelayMailboxRow(
                    row.getLong("mailbox_sequence"),
                    row.getObject("envelope_id", UUID::class.java),
                    row.getObject("server_accepted_at", OffsetDateTime::class.java).withOffsetSameInstant(ZoneOffset.UTC),
                    row.getObject("expires_at", OffsetDateTime::class.java).withOffsetSameInstant(ZoneOffset.UTC),
                    SignedEnvelope(
                        row.getInt("protocol_version"),
                        row.getObject("sender_user_id", UUID::class.java).toString(),
                        row.getObject("sender_device_id", UUID::class.java).toString(),
                        row.getObject("recipient_user_id", UUID::class.java).toString(),
                        row.getObject("recipient_device_id", UUID::class.java).toString(),
                        row.getInt("sender_key_version"),
                        row.getInt("recipient_key_version"),
                        row.getObject("message_id", UUID::class.java).toString(),
                        row.getString("message_type"),
                        row.getObject("client_created_at", OffsetDateTime::class.java).toInstant().toEpochMilli(),
                        Base64.getEncoder().encodeToString(row.getBytes("nonce")),
                        Base64.getEncoder().encodeToString(row.getBytes("ciphertext")),
                        Base64.getEncoder().encodeToString(row.getBytes("signature")),
                    ),
                )
            },
            userId,
            deviceId,
            afterSequence,
            limit,
        )

    fun acknowledgementStatus(
        userId: UUID,
        deviceId: UUID,
        envelopeId: UUID,
    ): String? =
        jdbcTemplate
            .query(
                """
                SELECT CASE WHEN status = 'ACKNOWLEDGED' THEN 'ACKNOWLEDGED'
                    WHEN expires_at <= statement_timestamp() OR status = 'EXPIRED' THEN 'EXPIRED'
                    ELSE status::text END
                FROM relay_envelopes
                WHERE recipient_user_id = ? AND recipient_device_id = ? AND envelope_id = ?
                """.trimIndent(),
                { row, _ -> row.getString(1) },
                userId,
                deviceId,
                envelopeId,
            ).singleOrNull()
}

data class RelayEnvelopeInput(
    val senderUserId: UUID,
    val senderDeviceId: UUID,
    val recipientUserId: UUID,
    val recipientDeviceId: UUID,
    val messageId: UUID,
    val protocolVersion: Short,
    val messageType: String,
    val clientCreatedAt: OffsetDateTime,
    val senderKeyVersion: Int,
    val recipientKeyVersion: Int,
    val nonce: ByteArray,
    val ciphertext: ByteArray,
    val associatedData: ByteArray?,
    val signature: ByteArray,
    val envelopeDigest: ByteArray,
)

data class RelayEnvelopeAcceptance(
    val envelopeId: UUID,
    val idempotent: Boolean,
    val acceptedAt: OffsetDateTime,
    val expiresAt: OffsetDateTime,
    @get:JsonIgnore val expired: Boolean,
)

class RelayReplayConflictException : IllegalStateException("Message ID conflicts with an existing envelope.")

class RelayEnvelopeExpiredException : IllegalStateException("Envelope expired during admission.")

data class RelayMailboxRow(
    @get:JsonIgnore val sequence: Long,
    val envelopeId: UUID,
    val acceptedAt: OffsetDateTime,
    val expiresAt: OffsetDateTime,
    val envelope: SignedEnvelope,
)

data class RelayMailboxPage(
    val envelopes: List<RelayMailboxRow>,
    val nextCursor: String?,
)
