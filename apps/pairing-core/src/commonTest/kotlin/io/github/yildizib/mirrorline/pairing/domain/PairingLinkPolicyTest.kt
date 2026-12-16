package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class PairingLinkPolicyTest {
    private val now = Instant.parse("2026-12-16T10:00:00Z")

    @Test
    fun `approval validity is 90 days and the clock margin is five minutes`() {
        assertEquals(90.days, PairingLinkPolicy.approvalValidity)
        assertEquals(5.minutes, PairingLinkPolicy.approvalClockMargin)
    }

    @Test
    fun `approval bounds accept validUntil after now up to 90 days plus the clock margin`() {
        assertTrue(PairingLinkPolicy.acceptsApproval(now, now + 1.milliseconds))
        assertTrue(PairingLinkPolicy.acceptsApproval(now, now + 1.hours))
        assertTrue(PairingLinkPolicy.acceptsApproval(now, now + 90.days))
        assertTrue(PairingLinkPolicy.acceptsApproval(now, now + 90.days + 5.minutes))
    }

    @Test
    fun `approval bounds refuse validUntil at or before now and anything beyond the margin`() {
        assertFalse(PairingLinkPolicy.acceptsApproval(now, now))
        assertFalse(PairingLinkPolicy.acceptsApproval(now, now - 1.seconds))
        assertFalse(PairingLinkPolicy.acceptsApproval(now, now + 90.days + 5.minutes + 1.milliseconds))
    }
}
