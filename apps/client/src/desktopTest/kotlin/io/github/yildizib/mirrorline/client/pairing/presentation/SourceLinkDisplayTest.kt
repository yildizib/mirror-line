package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Instant

class SourceLinkDisplayTest {
    private val validUntil = Instant.parse("2026-03-16T10:00:00Z")

    @Test
    fun unknownValidUntilShowsOnlyTheServerStatus() {
        assertEquals(SourceLinkDisplay.Active, sourceLinkDisplay(link(LinkStatus.Active, null), validUntil + 500.days))
        assertEquals(SourceLinkDisplay.Suspended, sourceLinkDisplay(link(LinkStatus.Suspended, null), validUntil))
    }

    @Test
    fun activeLinkIsActiveUntilItsValidUntilAndExpiredFromThatInstantOn() {
        val active = link(LinkStatus.Active, validUntil)

        assertEquals(SourceLinkDisplay.Active, sourceLinkDisplay(active, validUntil - 1.milliseconds))
        assertEquals(SourceLinkDisplay.Expired, sourceLinkDisplay(active, validUntil))
        assertEquals(SourceLinkDisplay.Expired, sourceLinkDisplay(active, validUntil + 1.milliseconds))
    }

    @Test
    fun suspendedLinkPastValidUntilIsExpiredNotSuspended() {
        assertEquals(
            SourceLinkDisplay.Expired,
            sourceLinkDisplay(link(LinkStatus.Suspended, validUntil), validUntil + 1.milliseconds),
        )
    }

    @Test
    fun expiredLinkOffersRemovalOnly() {
        val expired = SourceLinkDisplay.Expired

        assertFalse(expired.allowsSuspendAndResume)
    }

    @Test
    fun activeAndSuspendedLinksStillOfferSuspendAndResume() {
        assertTrue(SourceLinkDisplay.Active.allowsSuspendAndResume)
        assertTrue(SourceLinkDisplay.Suspended.allowsSuspendAndResume)
    }

    @Test
    fun removedStatusIsNeverShownAsActive() {
        val removed = link(LinkStatus.Removed, validUntil)
        assertEquals(SourceLinkDisplay.Removed, sourceLinkDisplay(removed, validUntil - 1.milliseconds))
    }

    @Test
    fun aFastPhoneClockShowsAValidLinkAsExpiredAndHidesItsSuspendControl() {
        val display = sourceLinkDisplay(link(LinkStatus.Active, validUntil), validUntil + 1.milliseconds)

        assertEquals(SourceLinkDisplay.Expired, display)
        assertFalse(display.allowsSuspendAndResume)
    }

    private fun link(
        status: LinkStatus,
        end: Instant?,
    ): SourceLink = SourceLink("challenge-1", "device-1", 1, status, 1, end)
}
