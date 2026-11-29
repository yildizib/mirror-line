package io.github.yildizib.mirrorline.server.shared

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Repository
import java.util.UUID

/**
 * Append-only, allowlisted codes and UUIDs only (enforced by PostgreSQL).
 * Lifecycle operation IDs use correlationId. No free-form context is accepted.
 * This writer joins the business transaction; use FailureSecurityAuditService for
 * evidence that must survive its rollback. Identifiers deliberately have no FKs.
 */
@Repository
class SecurityAuditPersistenceRepository(
    private val jdbcTemplate: JdbcTemplate,
) {
    fun append(
        eventType: String,
        result: String,
        userId: UUID? = null,
        deviceId: UUID? = null,
        sessionId: UUID? = null,
        pairingSessionId: UUID? = null,
        correlationId: UUID? = null,
        failureCode: String? = null,
    ): Long =
        jdbcTemplate.queryForObject(
            """
            INSERT INTO security_audit_events (
                event_type,
                result,
                user_id,
                device_id,
                session_id,
                pairing_session_id,
                correlation_id,
                failure_code
            ) VALUES (?, CAST(? AS audit_result), ?, ?, ?, ?, ?, ?)
            RETURNING audit_event_id
            """.trimIndent(),
            Long::class.java,
            eventType,
            result,
            userId,
            deviceId,
            sessionId,
            pairingSessionId,
            correlationId,
            failureCode,
        )!!
}
