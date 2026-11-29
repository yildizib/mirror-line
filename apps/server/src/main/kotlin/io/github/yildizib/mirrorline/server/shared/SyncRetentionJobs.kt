package io.github.yildizib.mirrorline.server.shared

import io.github.yildizib.mirrorline.server.push.PushWakeRepository
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Component

/** Each statement commits independently, so a failed job cannot delay others. */
@Component
class SyncRetentionJobs(
    private val jdbc: JdbcTemplate,
    private val push: PushWakeRepository,
    private val metrics: MaintenanceMetrics,
) {
    @Scheduled(fixedDelayString = "\${mirrorline.sync-retention-delay-ms:60000}")
    fun sweep() {
        metrics.run("mailbox_retention") { expireMailbox() }
        metrics.run("relay_replay_retention") { expireReplay() }
        metrics.run("push_retention") { push.removeIdle() }
        metrics.run("pairing_expiry") { expirePairings() }
        metrics.run("pairing_idempotency") { expireIdempotency("pairing_idempotency") }
        metrics.run("pairing_create_idempotency") { expireIdempotency("pairing_create_idempotency") }
        metrics.run("device_revoke_idempotency") { expireIdempotency("device_revoke_idempotency") }
    }

    fun expireMailbox(): Int =
        jdbc.update(
            """
            WITH due AS (
                SELECT envelope_id FROM relay_envelopes WHERE expires_at<=statement_timestamp()
                ORDER BY expires_at LIMIT 1000 FOR UPDATE SKIP LOCKED
            )
            DELETE FROM relay_envelopes WHERE envelope_id IN (SELECT envelope_id FROM due)
            """.trimIndent(),
        )

    fun expireReplay(): Int =
        jdbc.update(
            """
            WITH due AS (
                SELECT sender_user_id,sender_device_id,message_id FROM relay_replay_tombstones
                WHERE retained_until<=statement_timestamp()
                ORDER BY retained_until LIMIT 1000 FOR UPDATE SKIP LOCKED
            )
            DELETE FROM relay_replay_tombstones t USING due d
            WHERE t.sender_user_id=d.sender_user_id AND t.sender_device_id=d.sender_device_id AND t.message_id=d.message_id
            """.trimIndent(),
        )

    fun expirePairings(): Int =
        jdbc.update(
            """
            WITH due AS (
                SELECT pairing_session_id FROM pairing_sessions
                WHERE expires_at<=statement_timestamp()
                    AND state NOT IN ('COMPLETED','EXPIRED','CANCELLED','REJECTED','FAILED')
                ORDER BY expires_at LIMIT 1000 FOR UPDATE SKIP LOCKED
            ), expired AS (
                UPDATE pairing_sessions SET state='EXPIRED',terminal_at=statement_timestamp()
                WHERE pairing_session_id IN (SELECT pairing_session_id FROM due)
                RETURNING pairing_session_id,initiator_user_id,initiator_device_id
            )
            INSERT INTO security_audit_events(event_type,result,user_id,device_id,pairing_session_id)
            SELECT 'PAIRING_EXPIRED','SUCCESS',initiator_user_id,initiator_device_id,pairing_session_id FROM expired
            """.trimIndent(),
        )

    // Only internal fixed table names from sweep(), never request input.
    private fun expireIdempotency(table: String): Int =
        jdbc.update(
            """
            WITH due AS (
                SELECT ctid FROM $table WHERE expires_at<=statement_timestamp()
                ORDER BY expires_at LIMIT 1000 FOR UPDATE SKIP LOCKED
            )
            DELETE FROM $table WHERE ctid IN (SELECT ctid FROM due)
            """.trimIndent(),
        )
}
