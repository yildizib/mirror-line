package io.github.yildizib.mirrorline.calls.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Instant

class IncomingCallTest {
    private val now = Instant.parse("2026-12-15T19:00:00Z")
    private val source = id(1)
    private val sim = CallSim(0, id(2))
    private val ringing =
        IncomingCallEvent(IncomingCallId(source, id(3), sim), 1, now, IncomingCallState.Ringing, null)

    @Test
    fun onlyVerifiedViewEventsCanEnterCallHistory() {
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                id(4),
                source,
                id(5),
                1,
                "a".repeat(64),
                now,
                DeliveryPurpose.Event,
                SharingPermission.ViewCalls,
            )
        assertTrue(ringing.matches(header))
        assertFalse(ringing.matches(header.copy(senderId = id(6))))
        assertFalse(ringing.matches(header.copy(permission = SharingPermission.ViewSms)))
        val decline = header.copy(purpose = DeliveryPurpose.Action, permission = SharingPermission.DeclineCalls)
        assertFalse(ringing.matches(decline))
        assertFalse(ringing.copy(version = 2).matches(header))
    }

    @Test
    fun completedCallsCannotRingAgainOrMergeAcrossSimActivations() {
        val missed = ringing.copy(revision = 2, state = IncomingCallState.Missed)
        val replacement = ringing.call.copy(sim = sim.copy(activationId = id(6)))
        assertTrue(missed.advances(ringing))
        assertFalse(ringing.advances(ringing))
        assertFalse(ringing.copy(revision = 3).advances(missed))
        assertFalse(missed.copy(call = replacement).advances(ringing))
        assertFalse(missed.copy(version = 2).advances(ringing))
    }
}

private fun id(lastDigit: Int): String = "00000000-0000-4000-8000-00000000000$lastDigit"
