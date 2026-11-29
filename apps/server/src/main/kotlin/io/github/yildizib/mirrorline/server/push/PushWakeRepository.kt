package io.github.yildizib.mirrorline.server.push

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Repository
import java.time.OffsetDateTime
import java.util.UUID

/** Queue rows carry routing identities only; the token is looked up at claim time. */
@Repository
class PushWakeRepository(
    private val jdbc: JdbcTemplate,
) {
    fun enqueue(
        userId: UUID,
        deviceId: UUID,
    ) {
        jdbc.update(
            """
            INSERT INTO push_wake_jobs(recipient_user_id,recipient_device_id) VALUES (?,?)
            ON CONFLICT (recipient_user_id,recipient_device_id) DO UPDATE
            SET generation=push_wake_jobs.generation+1
            """.trimIndent(),
            userId,
            deviceId,
        )
    }

    fun claim(now: OffsetDateTime): WakeClaim? =
        jdbc
            .query(
                """
                WITH candidate AS (
                    SELECT j.recipient_user_id,j.recipient_device_id,d.fcm_token
                    FROM push_wake_jobs j JOIN devices d
                        ON d.user_id=j.recipient_user_id AND d.device_id=j.recipient_device_id
                    JOIN users u ON u.user_id=d.user_id
                    WHERE j.next_attempt_at<=? AND (j.lease_until IS NULL OR j.lease_until<=?)
                        AND d.status='ACTIVE' AND u.status='ACTIVE' AND length(trim(d.fcm_token))>0
                        AND EXISTS (
                            SELECT 1 FROM relay_envelopes e
                            WHERE e.recipient_user_id=j.recipient_user_id
                              AND e.recipient_device_id=j.recipient_device_id
                              AND e.status IN ('PENDING','DELIVERED') AND e.payload_purged_at IS NULL
                              AND e.expires_at>statement_timestamp()
                        )
                    ORDER BY j.next_attempt_at,j.recipient_device_id
                    LIMIT 1 FOR UPDATE OF j SKIP LOCKED
                )
                UPDATE push_wake_jobs j SET lease_id=gen_random_uuid(),lease_until=? + INTERVAL '2 minutes'
                FROM candidate c WHERE j.recipient_user_id=c.recipient_user_id AND j.recipient_device_id=c.recipient_device_id
                RETURNING j.recipient_user_id,j.recipient_device_id,j.generation,j.attempts,j.lease_id,c.fcm_token
                """.trimIndent(),
                { row, _ ->
                    WakeClaim(
                        row.getObject(1, UUID::class.java),
                        row.getObject(2, UUID::class.java),
                        row.getLong(3),
                        row.getInt(4),
                        row.getObject(5, UUID::class.java),
                        row.getString(6),
                    )
                },
                now,
                now,
                now,
            ).singleOrNull()

    fun complete(
        claim: WakeClaim,
        now: OffsetDateTime,
    ) {
        val removed =
            jdbc.update(
                """
                DELETE FROM push_wake_jobs WHERE recipient_user_id=? AND recipient_device_id=?
                    AND lease_id=? AND generation=?
                """.trimIndent(),
                claim.userId,
                claim.deviceId,
                claim.leaseId,
                claim.generation,
            )
        if (removed == 0) release(claim, now, 0)
    }

    fun release(
        claim: WakeClaim,
        next: OffsetDateTime,
        attempts: Int,
    ) {
        jdbc.update(
            """
            UPDATE push_wake_jobs SET lease_id=NULL,lease_until=NULL,
                attempts=?,next_attempt_at=?
            WHERE recipient_user_id=? AND recipient_device_id=? AND lease_id=?
            """.trimIndent(),
            attempts,
            next,
            claim.userId,
            claim.deviceId,
            claim.leaseId,
        )
    }

    fun removeIdle(): Int =
        jdbc.update(
            """
            WITH idle AS (
                SELECT j.recipient_user_id,j.recipient_device_id
                FROM push_wake_jobs j JOIN devices d
                    ON d.user_id=j.recipient_user_id AND d.device_id=j.recipient_device_id
                JOIN users u ON u.user_id=d.user_id
                WHERE d.status<>'ACTIVE' OR u.status<>'ACTIVE' OR NOT EXISTS (
                    SELECT 1 FROM relay_envelopes e
                    WHERE e.recipient_user_id=j.recipient_user_id AND e.recipient_device_id=j.recipient_device_id
                        AND e.status IN ('PENDING','DELIVERED') AND e.payload_purged_at IS NULL
                        AND e.expires_at>statement_timestamp()
                )
                LIMIT 1000 FOR UPDATE OF j SKIP LOCKED
            )
            DELETE FROM push_wake_jobs j USING idle i
            WHERE j.recipient_user_id=i.recipient_user_id AND j.recipient_device_id=i.recipient_device_id
            """.trimIndent(),
        )
}

// Deliberately not a data class: generated toString must not expose the token.
class WakeClaim(
    val userId: UUID,
    val deviceId: UUID,
    val generation: Long,
    val attempts: Int,
    val leaseId: UUID,
    val token: String,
)
