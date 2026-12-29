package io.github.yildizib.mirrorline.server.account.presentation

import org.springframework.beans.factory.annotation.Value
import org.springframework.stereotype.Component
import java.time.Clock

private const val SECONDS_PER_WINDOW = 60L
private const val MAX_BUCKETS = 10_000

internal enum class RegistrationOperation {
    Register,
    Verify,
    Resend,
    CheckSession,
    RefreshSession,
    RevokeSession,
    IssueSecurityCode,
    ConfirmSecurity,
    OfferPairing,
    TouchPairing,
    ClaimManualPairing,
    ReadPairingEligibility,
}

@Component
internal class RegistrationRequestLimits(
    private val clock: Clock,
    @Value("\${mirrorline.registration.requests-per-ip:30}") private val perIp: Int,
    @Value("\${mirrorline.registration.requests-per-account:10}") private val perAccount: Int,
) {
    private val counts = mutableMapOf<Bucket, Int>()
    private var window = Long.MIN_VALUE

    @Synchronized
    fun retryAfterSeconds(
        operation: RegistrationOperation,
        ip: String,
        email: String,
    ): Long? {
        val seconds = clock.instant().epochSecond
        val currentWindow = Math.floorDiv(seconds, SECONDS_PER_WINDOW)
        if (currentWindow != window) {
            counts.clear()
            window = currentWindow
        }
        val ipBucket = Bucket(operation, clientIp = ip)
        val accountBucket = Bucket(operation, email = email)
        val ipCount = counts.getOrDefault(ipBucket, 0)
        val accountCount = counts.getOrDefault(accountBucket, 0)
        if (ipCount >= perIp || accountCount >= perAccount || counts.size >= MAX_BUCKETS) {
            return SECONDS_PER_WINDOW - Math.floorMod(seconds, SECONDS_PER_WINDOW)
        }
        counts[ipBucket] = ipCount + 1
        counts[accountBucket] = accountCount + 1
        return null
    }

    private data class Bucket(
        val operation: RegistrationOperation,
        val clientIp: String? = null,
        val email: String? = null,
    )
}
