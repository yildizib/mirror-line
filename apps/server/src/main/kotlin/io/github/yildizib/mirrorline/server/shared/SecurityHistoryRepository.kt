package io.github.yildizib.mirrorline.server.shared

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Repository
import java.time.OffsetDateTime
import java.util.UUID

data class SecurityEventView(
    val id: Long,
    val eventType: String,
    val result: String,
    val deviceId: UUID?,
    val sessionId: UUID?,
    val pairingSessionId: UUID?,
    val correlationId: UUID?,
    val reasonCode: String?,
    val occurredAt: OffsetDateTime,
)

data class LastLoginView(
    val occurredAt: OffsetDateTime?,
    val deviceId: UUID?,
)

@Repository
class SecurityHistoryRepository(
    private val jdbc: JdbcTemplate,
) {
    fun history(
        userId: UUID,
        limit: Int,
        before: Long?,
    ): List<SecurityEventView> =
        jdbc.query(
            """
            SELECT audit_event_id, event_type, result::text, device_id, session_id,
                pairing_session_id, correlation_id, failure_code, occurred_at
            FROM security_audit_events WHERE user_id = ? AND (?::bigint IS NULL OR audit_event_id < ?)
                AND security_audit_expires_at(occurred_at) > CURRENT_TIMESTAMP
            ORDER BY audit_event_id DESC LIMIT ?
            """.trimIndent(),
            { row, _ ->
                SecurityEventView(
                    row.getLong("audit_event_id"),
                    row.getString("event_type"),
                    row.getString("result"),
                    row.getObject("device_id", UUID::class.java),
                    row.getObject("session_id", UUID::class.java),
                    row.getObject("pairing_session_id", UUID::class.java),
                    row.getObject("correlation_id", UUID::class.java),
                    row.getString("failure_code"),
                    row.getObject("occurred_at", OffsetDateTime::class.java),
                )
            },
            userId,
            before,
            before,
            limit,
        )

    fun lastLogin(userId: UUID): LastLoginView =
        jdbc.queryForObject(
            "SELECT last_successful_login_at, last_login_device_id FROM users WHERE user_id = ?",
            { row, _ ->
                LastLoginView(
                    row.getObject("last_successful_login_at", OffsetDateTime::class.java),
                    row.getObject("last_login_device_id", UUID::class.java),
                )
            },
            userId,
        )!!
}
