package io.github.yildizib.mirrorline.server.shared

import org.springframework.context.annotation.Configuration
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.scheduling.annotation.EnableScheduling
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional

@Configuration
@EnableScheduling
class SecuritySchedulingConfiguration

/** Bounded, repeatable batches; concurrent workers skip each other's rows. */
@Service
class SecurityRetentionService(
    private val jdbc: JdbcTemplate,
) {
    @Transactional
    fun maintain(): Int {
        jdbc.update(
            """
            WITH invalid AS (
                SELECT s.session_id,
                    CASE WHEN d.status NOT IN ('ACTIVE', 'PENDING') THEN 'DEVICE_REVOKED'
                         ELSE 'SECURITY_INVALIDATION' END AS reason
                FROM sessions s JOIN users u ON u.user_id = s.user_id
                JOIN devices d ON d.user_id = s.user_id AND d.device_id = s.device_id
                WHERE s.status = 'ACTIVE' AND s.expires_at > CURRENT_TIMESTAMP
                    AND (u.status <> 'ACTIVE' OR d.status NOT IN ('ACTIVE', 'PENDING'))
                ORDER BY s.issued_at LIMIT 1000 FOR UPDATE OF s SKIP LOCKED
            )
            UPDATE sessions s SET status = 'REVOKED', revoked_at = CURRENT_TIMESTAMP, end_reason = invalid.reason
            FROM invalid WHERE s.session_id = invalid.session_id
            """.trimIndent(),
        )
        jdbc.update(
            """
            WITH due AS (
                SELECT session_id FROM sessions WHERE status = 'ACTIVE' AND expires_at <= CURRENT_TIMESTAMP
                ORDER BY expires_at LIMIT 1000 FOR UPDATE SKIP LOCKED
            )
            UPDATE sessions SET status = 'EXPIRED', end_reason = 'EXPIRED'
            WHERE session_id IN (SELECT session_id FROM due)
            """.trimIndent(),
        )
        return jdbc.update(
            """
            WITH due AS (
                SELECT audit_event_id FROM security_audit_events
                WHERE security_audit_expires_at(occurred_at) <= CURRENT_TIMESTAMP
                ORDER BY occurred_at LIMIT 1000 FOR UPDATE SKIP LOCKED
            )
            DELETE FROM security_audit_events WHERE audit_event_id IN (SELECT audit_event_id FROM due)
            """.trimIndent(),
        )
    }
}

@Service
class SecurityRetentionScheduler(
    private val retention: SecurityRetentionService,
    private val metrics: MaintenanceMetrics,
) {
    @Scheduled(fixedDelayString = "\${mirrorline.security-retention-delay-ms:60000}")
    fun sweep() {
        metrics.run("security_retention") { retention.maintain() }
    }
}
