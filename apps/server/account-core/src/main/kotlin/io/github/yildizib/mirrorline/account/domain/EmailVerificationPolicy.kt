package io.github.yildizib.mirrorline.account.domain

import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

object EmailVerificationPolicy {
    private const val CODE_LENGTH = 6
    private const val MAX_FAILED_ATTEMPTS = 5
    private const val MAX_CODES_PER_WINDOW = 5
    private val codeLifetime = 10.minutes
    private val resendInterval = 60.seconds
    private val issuanceWindow = 1.hours

    fun hasValidCodeFormat(code: String): Boolean = code.length == CODE_LENGTH && code.all { it in '0'..'9' }

    fun canVerify(
        issuedAt: Instant,
        failedAttempts: Int,
        now: Instant,
    ): Boolean =
        failedAttempts in 0 until MAX_FAILED_ATTEMPTS &&
            now >= issuedAt &&
            now < issuedAt + codeLifetime

    fun canIssue(
        recentIssuanceTimes: List<Instant>,
        now: Instant,
    ): Boolean {
        val resendCutoff = now - resendInterval
        val windowStart = now - issuanceWindow
        return recentIssuanceTimes.none { it > resendCutoff } &&
            recentIssuanceTimes.count { it > windowStart } < MAX_CODES_PER_WINDOW
    }

    fun canReplace(
        failedAttempts: Int,
        recentIssuanceTimes: List<Instant>,
        now: Instant,
    ): Boolean = failedAttempts in 0 until MAX_FAILED_ATTEMPTS && canIssue(recentIssuanceTimes, now)
}
