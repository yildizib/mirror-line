package io.github.yildizib.mirrorline.calls.application

import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class CallDeclineAccessTest {
    private val now = Instant.parse("2026-12-15T19:00:00Z")
    private val call = IncomingCallId(id(1), id(2), CallSim(0, id(3)))
    private val ringing = IncomingCallEvent(call, 1, now, IncomingCallState.Ringing, null)
    private val authority = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, 1, now + 30.seconds)
    private val consent = SourceConsent(1, setOf(SharingPermission.DeclineCalls))
    private val access = CallDeclineAccess(id(4), 1, authority, consent, setOf(0), ringing)
    private val header =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            id(5),
            id(4),
            call.sourceId,
            1,
            "a".repeat(64),
            now + 10.seconds,
            DeliveryPurpose.Action,
            SharingPermission.DeclineCalls,
        )

    @Test
    fun declineRequiresTheOriginalRingingCallAndItsCurrentSlot() {
        assertTrue(access.permits(header, call, now))
        assertFalse(access.copy(target = null).permits(header, call, now))
        val ended = ringing.copy(state = IncomingCallState.Answered)
        assertFalse(access.copy(target = ended).permits(header, call, now))
        val other = call.copy(sim = call.sim.copy(activationId = id(6)))
        assertFalse(access.permits(header, other, now))
        assertFalse(access.copy(grantedSlots = emptySet()).permits(header, call, now))
    }

    @Test
    fun viewOnlyRevokedAndExpiredRequestsCannotDecline() {
        val viewOnly = consent.copy(permissions = setOf(SharingPermission.ViewCalls))
        assertFalse(access.copy(consent = viewOnly).permits(header, call, now))
        assertFalse(access.copy(consent = consent.copy(revision = 2)).permits(header, call, now))
        assertFalse(access.permits(header, call, header.expiresAt))
        assertFalse(access.permits(header.copy(senderId = id(6)), call, now))
        assertFalse(access.permits(header.copy(authorityGeneration = 2), call, now))
    }
}

private fun id(lastDigit: Int): String = "00000000-0000-4000-8000-00000000000$lastDigit"
