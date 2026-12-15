package io.github.yildizib.mirrorline.pairing.domain

import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

object PairingClaimPolicy {
    private val challengeLifetime = 3.minutes

    fun expiresAt(issuedAt: Instant): Instant = issuedAt + challengeLifetime

    fun isOpen(
        issuedAt: Instant,
        now: Instant,
    ): Boolean = now >= issuedAt && now < expiresAt(issuedAt)
}
