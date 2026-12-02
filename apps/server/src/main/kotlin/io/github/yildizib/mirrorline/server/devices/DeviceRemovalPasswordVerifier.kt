package io.github.yildizib.mirrorline.server.devices

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Propagation
import org.springframework.transaction.annotation.Transactional
import java.util.UUID

/** Each attempt commits independently, including when the removal is rejected. */
@Service
class DeviceRemovalPasswordVerifier(
    private val jdbc: JdbcTemplate,
    private val encoder: PasswordEncoder,
) {
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    fun verify(
        userId: UUID,
        password: String?,
    ): Boolean {
        val attempts =
            jdbc.queryForObject(
                """
                INSERT INTO device_removal_attempts (user_id, window_started_at, attempts)
                VALUES (?, CURRENT_TIMESTAMP, 1)
                ON CONFLICT (user_id) DO UPDATE SET
                  window_started_at = CASE WHEN device_removal_attempts.window_started_at <= CURRENT_TIMESTAMP - INTERVAL '5 minutes'
                    THEN CURRENT_TIMESTAMP ELSE device_removal_attempts.window_started_at END,
                  attempts = CASE WHEN device_removal_attempts.window_started_at <= CURRENT_TIMESTAMP - INTERVAL '5 minutes'
                    THEN 1 ELSE device_removal_attempts.attempts + 1 END
                RETURNING attempts
                """.trimIndent(),
                Int::class.java,
                userId,
            )!!
        if (attempts > 5) return false
        val hash =
            jdbc
                .query(
                    "SELECT password_hash FROM users WHERE user_id=? AND status='ACTIVE'",
                    { rs, _ -> rs.getString(1) },
                    userId,
                ).firstOrNull()
        return password != null && password.length <= 256 && hash != null && encoder.matches(password, hash)
    }
}
