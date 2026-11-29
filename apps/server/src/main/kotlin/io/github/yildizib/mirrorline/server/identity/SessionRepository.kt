package io.github.yildizib.mirrorline.server.identity

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.jdbc.core.RowMapper
import org.springframework.stereotype.Repository
import java.sql.ResultSet
import java.time.OffsetDateTime
import java.util.UUID

data class SessionRecord(
    val sessionId: UUID,
    val userId: UUID,
    val deviceId: UUID,
    val accessExpiresAt: OffsetDateTime,
    val refreshExpiresAt: OffsetDateTime,
    val deviceStatus: String = "ACTIVE",
)

data class SessionView(
    val sessionId: UUID,
    val deviceId: UUID,
    val issuedAt: OffsetDateTime,
    val lastUsedAt: OffsetDateTime?,
    val expiresAt: OffsetDateTime,
    val status: String,
    val endedAt: OffsetDateTime?,
    val endReason: String?,
    val current: Boolean = false,
)

@Repository
class SessionRepository(
    private val jdbcTemplate: JdbcTemplate,
) {
    fun create(
        userId: UUID,
        deviceId: UUID,
        accessHash: ByteArray,
        accessExpiresAt: OffsetDateTime,
        refreshHash: ByteArray,
        refreshExpiresAt: OffsetDateTime,
    ): SessionRecord =
        jdbcTemplate.queryForObject(
            """
            INSERT INTO sessions (
                user_id, device_id, session_fingerprint, access_token_hash, access_expires_at,
                refresh_token_hash, refresh_expires_at, expires_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?) RETURNING session_id
            """.trimIndent(),
            RowMapper { result: ResultSet, _: Int ->
                SessionRecord(
                    result.getObject("session_id", UUID::class.java),
                    userId,
                    deviceId,
                    accessExpiresAt,
                    refreshExpiresAt,
                )
            },
            userId,
            deviceId,
            java.util.Base64
                .getUrlEncoder()
                .withoutPadding()
                .encodeToString(refreshHash),
            accessHash,
            accessExpiresAt,
            refreshHash,
            refreshExpiresAt,
            refreshExpiresAt,
        )!!

    fun findActiveAccess(accessHash: ByteArray): SessionRecord? =
        jdbcTemplate
            .query(
                """
                SELECT s.session_id, s.user_id, s.device_id, s.access_expires_at, s.refresh_expires_at, d.status::text device_status
                FROM sessions s JOIN devices d ON d.user_id = s.user_id AND d.device_id = s.device_id
                JOIN users u ON u.user_id = s.user_id
                WHERE s.access_token_hash = ? AND s.status = 'ACTIVE'
                  AND s.access_expires_at > CURRENT_TIMESTAMP AND s.expires_at > CURRENT_TIMESTAMP
                  AND d.status IN ('ACTIVE', 'PENDING') AND u.status = 'ACTIVE'
                """.trimIndent(),
                recordMapper,
                accessHash,
            ).firstOrNull()

    fun rotateRefresh(
        refreshHash: ByteArray,
        accessHash: ByteArray,
        accessExpiresAt: OffsetDateTime,
        nextRefreshHash: ByteArray,
        refreshExpiresAt: OffsetDateTime,
    ): SessionRecord? =
        jdbcTemplate
            .query(
                """
                UPDATE sessions SET access_token_hash = ?, access_expires_at = ?, refresh_token_hash = ?,
                    refresh_expires_at = ?, expires_at = ?, last_used_at = CURRENT_TIMESTAMP
                WHERE refresh_token_hash = ? AND status = 'ACTIVE' AND refresh_expires_at > CURRENT_TIMESTAMP
                    AND expires_at > CURRENT_TIMESTAMP
                    AND EXISTS (SELECT 1 FROM devices d JOIN users u ON u.user_id = d.user_id
                        WHERE d.user_id = sessions.user_id AND d.device_id = sessions.device_id
                          AND d.status IN ('ACTIVE', 'PENDING') AND u.status = 'ACTIVE')
                RETURNING session_id, user_id, device_id, access_expires_at, refresh_expires_at, 'ACTIVE'::text device_status
                """.trimIndent(),
                recordMapper,
                accessHash,
                accessExpiresAt,
                nextRefreshHash,
                refreshExpiresAt,
                refreshExpiresAt,
                refreshHash,
            ).firstOrNull()

    fun listForUser(
        userId: UUID,
        limit: Int = 50,
        before: UUID? = null,
        activeOnly: Boolean = false,
    ): List<SessionView> =
        jdbcTemplate.query(
            """
            SELECT session_id, device_id, issued_at, last_used_at, expires_at, status::text, ended_at, end_reason
            FROM sessions WHERE user_id = ? AND device_id IS NOT NULL
                AND (NOT ? OR (status = 'ACTIVE' AND expires_at > CURRENT_TIMESTAMP))
                AND (?::uuid IS NULL OR (issued_at, session_id) <
                    (SELECT issued_at, session_id FROM sessions WHERE user_id = ? AND session_id = ?))
            ORDER BY issued_at DESC, session_id DESC LIMIT ?
            """.trimIndent(),
            RowMapper { result, _ ->
                SessionView(
                    result.getObject("session_id", UUID::class.java),
                    result.getObject("device_id", UUID::class.java),
                    result.getObject("issued_at", OffsetDateTime::class.java),
                    result.getObject("last_used_at", OffsetDateTime::class.java),
                    result.getObject("expires_at", OffsetDateTime::class.java),
                    result.getString("status"),
                    result.getObject("ended_at", OffsetDateTime::class.java),
                    result.getString("end_reason"),
                )
            },
            userId,
            activeOnly,
            before,
            userId,
            before,
            limit,
        )

    fun revoke(
        userId: UUID,
        sessionId: UUID,
        reason: String = "USER_REVOKED",
    ): Int =
        jdbcTemplate.update(
            """
            UPDATE sessions SET status = 'REVOKED', revoked_at = CURRENT_TIMESTAMP, end_reason = ?
            WHERE user_id = ? AND session_id = ? AND status = 'ACTIVE' AND expires_at > CURRENT_TIMESTAMP
            """.trimIndent(),
            reason,
            userId,
            sessionId,
        )

    fun revokeForDevice(
        userId: UUID,
        deviceId: UUID,
    ) {
        jdbcTemplate.update(
            """
            UPDATE sessions SET status = 'REVOKED', revoked_at = CURRENT_TIMESTAMP, end_reason = 'DEVICE_REVOKED'
            WHERE user_id = ? AND device_id = ? AND status = 'ACTIVE'
            """.trimIndent(),
            userId,
            deviceId,
        )
    }

    fun revokeAll(userId: UUID) {
        jdbcTemplate.update(
            """
            UPDATE sessions SET status = 'REVOKED', revoked_at = CURRENT_TIMESTAMP, end_reason = 'SECURITY_INVALIDATION'
            WHERE user_id = ? AND status = 'ACTIVE'
            """.trimIndent(),
            userId,
        )
    }

    fun expireForUser(userId: UUID): Int =
        jdbcTemplate.update(
            "UPDATE sessions SET status = 'EXPIRED', end_reason = 'EXPIRED' WHERE user_id = ? AND status = 'ACTIVE' AND expires_at <= CURRENT_TIMESTAMP",
            userId,
        )

    fun findForUser(
        userId: UUID,
        sessionId: UUID,
    ): SessionView? =
        jdbcTemplate
            .query(
                """
                SELECT session_id, device_id, issued_at, last_used_at, expires_at, status::text, ended_at, end_reason
                FROM sessions WHERE user_id = ? AND session_id = ? AND device_id IS NOT NULL
                """.trimIndent(),
                { row, _ ->
                    SessionView(
                        row.getObject("session_id", UUID::class.java),
                        row.getObject("device_id", UUID::class.java),
                        row.getObject("issued_at", OffsetDateTime::class.java),
                        row.getObject("last_used_at", OffsetDateTime::class.java),
                        row.getObject("expires_at", OffsetDateTime::class.java),
                        row.getString("status"),
                        row.getObject("ended_at", OffsetDateTime::class.java),
                        row.getString("end_reason"),
                    )
                },
                userId,
                sessionId,
            ).firstOrNull()

    private companion object {
        val recordMapper =
            RowMapper { result: ResultSet, _: Int ->
                SessionRecord(
                    result.getObject("session_id", UUID::class.java),
                    result.getObject("user_id", UUID::class.java),
                    result.getObject("device_id", UUID::class.java),
                    result.getObject("access_expires_at", OffsetDateTime::class.java),
                    result.getObject("refresh_expires_at", OffsetDateTime::class.java),
                    result.getString("device_status"),
                )
            }
    }
}
