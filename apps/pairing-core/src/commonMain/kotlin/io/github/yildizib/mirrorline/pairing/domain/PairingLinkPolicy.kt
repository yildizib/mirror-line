package io.github.yildizib.mirrorline.pairing.domain

import kotlin.time.Duration
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

/**
 * Lifetime rules for a signed device link approval, shared by the Primary client that signs it and the
 * server that accepts it. The 90-day value was approved by the user on 2026-12-16; see ADR 0004.
 * Revocation, not expiry, is the control that cuts a link short. There is no renewal yet.
 */
object PairingLinkPolicy {
    /** Validity the Primary signs into an approval, counted from the moment it signs. */
    val approvalValidity: Duration = 90.days

    /**
     * Tolerated skew between the Primary's clock and the server's clock when the Primary computes validUntil.
     * The Primary signs now + 90 days on its own clock, so a clock that runs fast would otherwise push validUntil
     * past the server's limit. Five minutes covers ordinary unsynchronised clocks and request latency, and it adds
     * only five minutes to a 90-day link.
     */
    val approvalClockMargin: Duration = 5.minutes

    /**
     * True when an approval's validUntil lies strictly after [now] and no later than
     * [now] + [approvalValidity] + [approvalClockMargin]. Anything else is refused.
     */
    fun acceptsApproval(
        now: Instant,
        validUntil: Instant,
    ): Boolean = validUntil > now && validUntil <= now + approvalValidity + approvalClockMargin
}
