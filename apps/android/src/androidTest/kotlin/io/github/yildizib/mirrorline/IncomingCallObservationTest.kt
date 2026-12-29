package io.github.yildizib.mirrorline

import android.telephony.TelephonyManager
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class IncomingCallObservationTest {
    private val now = Instant.parse("2026-12-29T10:00:00Z")
    private val sim = CallSim(0, "00000000-0000-4000-8000-000000000003")
    private val sourceId = "00000000-0000-4000-8000-000000000001"
    private val callers = FakeCallers()
    private val late = mutableListOf<String>()
    private val lookups = mutableListOf<List<String>>()
    private var saved: ContactCard? = null
    private val observation =
        IncomingCallObservation(
            sourceId,
            sim,
            callers,
            { "n$it" },
            late::add,
            { numbers -> saved.also { lookups += numbers } },
        ).also {
            it.update(TelephonyManager.CALL_STATE_IDLE, now)
        }

    private class FakeCallers : ScreenedCallers {
        var known: String? = null
        val ended = mutableListOf<String>()

        override fun ringing(
            callId: String,
            at: Instant,
            late: (String) -> Unit,
        ): String? = known

        override fun ended(
            callId: String,
            at: Instant,
        ) {
            ended.add(callId)
        }
    }

    @Test
    fun ringWithAKnownNumberCarriesItNormalized() {
        callers.known = "+1202"
        val ring = observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!
        assertEquals("n+1202", ring.caller)
        assertEquals(0L, ring.revision)
    }

    @Test
    fun ringWithoutANumberHasNoCaller() {
        assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!.caller)
    }

    @Test
    fun lateNumberAdvancesTheRingingCall() {
        val ring = observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!
        val update = observation.late("+1202", now + 2.seconds)!!
        assertEquals(ring.call, update.call)
        assertEquals(IncomingCallState.Ringing, update.state)
        assertEquals(1L, update.revision)
        assertEquals("n+1202", update.caller)
        assertEquals(true, update.advances(ring))
    }

    @Test
    fun endAfterALateNumberKeepsTheCallerAndAdvancesAgain() {
        observation.update(TelephonyManager.CALL_STATE_RINGING, now)
        observation.late("+1202", now + 1.seconds)
        val end = observation.update(TelephonyManager.CALL_STATE_IDLE, now + 5.seconds)!!
        assertEquals(2L, end.revision)
        assertEquals(IncomingCallState.Unknown, end.state)
        assertEquals("n+1202", end.caller)
    }

    @Test
    fun endWithoutANumberIsRevisionOneAndTellsTheCorrelator() {
        val ring = observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!
        val end = observation.update(TelephonyManager.CALL_STATE_IDLE, now + 5.seconds)!!
        assertEquals(1L, end.revision)
        assertNull(end.caller)
        assertEquals(listOf(ring.call.callId), callers.ended)
    }

    @Test
    fun lateNumberAfterTheCallEndedIsIgnored() {
        observation.update(TelephonyManager.CALL_STATE_RINGING, now)
        observation.update(TelephonyManager.CALL_STATE_IDLE, now + 1.seconds)
        assertNull(observation.late("+1202", now + 2.seconds))
    }

    @Test
    fun lateNumberIsIgnoredWhenTheCallerIsAlreadyKnown() {
        callers.known = "+1202"
        observation.update(TelephonyManager.CALL_STATE_RINGING, now)
        assertNull(observation.late("+1203", now + 1.seconds))
    }

    @Test
    fun ringWithAKnownNumberCarriesTheSavedContact() {
        callers.known = "+1202"
        saved = ContactCard("Test Person", null)
        val ring = observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!
        assertEquals(saved, ring.contact)
        assertEquals(listOf(listOf("+1202", "n+1202")), lookups)
    }

    @Test
    fun ringWithoutANumberLooksNothingUp() {
        saved = ContactCard("Test Person", null)
        assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!.contact)
        assertEquals(emptyList<List<String>>(), lookups)
    }

    @Test
    fun ringWithAnUnknownNumberHasNoContact() {
        callers.known = "+1202"
        assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now)!!.contact)
    }

    @Test
    fun lateNumberLooksTheContactUpAndTheEndKeepsIt() {
        observation.update(TelephonyManager.CALL_STATE_RINGING, now)
        saved = ContactCard("Test Person", null)
        assertEquals(saved, observation.late("+1202", now + 1.seconds)!!.contact)
        assertEquals(saved, observation.update(TelephonyManager.CALL_STATE_IDLE, now + 5.seconds)!!.contact)
    }
}
