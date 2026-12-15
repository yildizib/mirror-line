package io.github.yildizib.mirrorline.server.account.presentation

import io.github.yildizib.mirrorline.account.domain.SignInBackoff
import org.springframework.stereotype.Component
import java.time.Clock
import java.time.Duration
import java.time.Instant

private const val MAX_TRACKED_ATTEMPTS = 10_000
private const val MAX_FAILURE_STEPS = 4

@Component
internal class SignInAttempts(
    private val clock: Clock,
) {
    private val active = mutableSetOf<String>()
    private val failures = mutableMapOf<String, Failure>()

    @Synchronized
    fun begin(
        email: String,
        ip: String,
    ): Long? {
        val keys = listOf("account:$email", "ip:$ip")
        val now = clock.instant()
        failures.values.removeIf { it.lastFailureAt < now.minus(Duration.ofDays(1)) }
        val retry = keys.maxOf { retryAfter(it, now) }
        if (retry > 0) return retry
        return if (keys.any(active::contains) || failures.size + active.size >= MAX_TRACKED_ATTEMPTS) {
            1L
        } else {
            active += keys
            null
        }
    }

    @Synchronized
    fun complete(
        email: String,
        ip: String,
        accepted: Boolean?,
    ) {
        val accountKey = "account:$email"
        val ipKey = "ip:$ip"
        active.removeAll(listOf(accountKey, ipKey))
        if (accepted == true) failures.remove(accountKey)
        if (accepted == false) {
            recordFailure(accountKey)
            recordFailure(ipKey)
        }
    }

    private fun recordFailure(key: String) {
        val count = (failures.getOrDefault(key, Failure(0, Instant.EPOCH)).count + 1).coerceAtMost(MAX_FAILURE_STEPS)
        failures[key] = Failure(count, clock.instant())
    }

    private fun retryAfter(
        key: String,
        now: Instant,
    ): Long {
        val failure = failures[key] ?: return 0L
        val retryAt = failure.lastFailureAt.plusSeconds(SignInBackoff.secondsAfterFailure(failure.count))
        return Duration.between(now, retryAt).toMillis().coerceAtLeast(0).let { millis ->
            val millisPerSecond = Duration.ofSeconds(1).toMillis()
            Math.ceilDiv(millis, millisPerSecond)
        }
    }

    private data class Failure(
        val count: Int,
        val lastFailureAt: Instant,
    )
}
