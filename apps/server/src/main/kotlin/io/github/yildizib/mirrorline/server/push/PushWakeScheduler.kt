package io.github.yildizib.mirrorline.server.push

import io.github.yildizib.mirrorline.server.shared.MaintenanceMetrics
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Component
import java.time.Clock
import java.time.OffsetDateTime

@Component
class PushWakeScheduler(
    private val jobs: PushWakeRepository,
    private val gateway: PushGateway,
    private val clock: Clock,
    private val metrics: MaintenanceMetrics,
) {
    @Scheduled(
        fixedDelayString = "\${mirrorline.push-wake-delay-ms:5000}",
        initialDelayString = "\${mirrorline.push-wake-delay-ms:5000}",
    )
    fun sweep() {
        metrics.run("push_wake") {
            repeat(50) {
                if (!deliverOne()) return@run
            }
        }
    }

    /** Claim commits before network I/O. Expired leases allow crash recovery. */
    fun deliverOne(): Boolean {
        val claim = jobs.claim(OffsetDateTime.now(clock)) ?: return false
        val accepted =
            try {
                gateway.sendWakeSignal(claim.token).accepted
            } catch (_: Exception) {
                false
            }
        val now = OffsetDateTime.now(clock)
        if (accepted) {
            jobs.complete(claim, now)
            metrics.record("push_delivery", "success")
        } else {
            val attempts = (claim.attempts.coerceAtMost(9) + 1)
            val seconds = (5L shl (attempts - 1)).coerceAtMost(900)
            jobs.release(claim, now.plusSeconds(seconds), attempts)
            metrics.record("push_delivery", "retry")
        }
        return true
    }
}
