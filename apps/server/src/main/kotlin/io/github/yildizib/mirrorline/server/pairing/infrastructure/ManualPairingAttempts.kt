package io.github.yildizib.mirrorline.server.pairing.infrastructure

import jakarta.persistence.Entity
import jakarta.persistence.Id
import jakarta.persistence.Table
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.stereotype.Component
import java.time.Clock
import java.time.Instant
import kotlin.time.Duration.Companion.minutes
import kotlin.time.toJavaDuration

private const val MAX_ATTEMPTS = 5
private val manualAttemptWindow = 3.minutes.toJavaDuration()

@Component
internal class ManualPairingAttempts(
    private val rows: ManualPairingAttemptRows,
    private val clock: Clock,
) {
    // The caller holds the verified account lock for the whole transaction.
    fun takeAttempt(accountId: Long): Boolean {
        val now = clock.instant()
        val window = rows.findById(accountId).orElse(null)
        return when {
            window == null -> {
                rows.save(ManualPairingAttemptRow(accountId, 1, now.plus(manualAttemptWindow)))
                true
            }

            now >= window.resetAt -> {
                window.resetAt = now.plus(manualAttemptWindow)
                window.attempts = 1
                true
            }

            window.attempts < MAX_ATTEMPTS -> {
                window.attempts++
                true
            }

            else -> {
                false
            }
        }
    }
}

internal interface ManualPairingAttemptRows : JpaRepository<ManualPairingAttemptRow, Long>

@Entity
@Table(name = "manual_pairing_attempts")
internal class ManualPairingAttemptRow(
    @Id val accountId: Long,
    var attempts: Int,
    var resetAt: Instant,
)
