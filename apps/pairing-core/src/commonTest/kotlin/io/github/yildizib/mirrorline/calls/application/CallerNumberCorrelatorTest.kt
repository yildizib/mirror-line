package io.github.yildizib.mirrorline.calls.application

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class CallerNumberCorrelatorTest {
    private val start = Instant.parse("2026-12-29T10:00:00Z")
    private val correlator = CallerNumberCorrelator()

    @Test
    fun numberBeforeRingJoinsTheRing() {
        assertNull(correlator.screened("+12025550101", start))
        assertEquals(CallerJoin("a", "+12025550101"), correlator.ringing("a", start + 1.seconds))
    }

    @Test
    fun numberAfterRingJoinsTheOpenRing() {
        assertNull(correlator.ringing("a", start))
        assertEquals(CallerJoin("a", "+12025550101"), correlator.screened("+12025550101", start + 2.seconds))
    }

    @Test
    fun missingNumberLeavesTheRingWithoutOne() {
        assertNull(correlator.ringing("a", start))
        correlator.ended("a", start + 5.seconds)
        assertNull(correlator.screened("+12025550101", start + 6.seconds))
    }

    @Test
    fun numberOlderThanTheWindowIsNotUsed() {
        correlator.screened("+12025550101", start)
        assertNull(correlator.ringing("a", start + 3.seconds))
    }

    @Test
    fun numberFromACallThatNeverRangIsNotGivenToTheNextCall() {
        correlator.screened("+12025550101", start)
        assertNull(correlator.ringing("b", start + 4.seconds))
    }

    @Test
    fun numberJustInsideTheWindowIsUsed() {
        correlator.screened("+12025550101", start)
        assertEquals("+12025550101", correlator.ringing("a", start + 2.seconds)?.number)
    }

    @Test
    fun ringOlderThanTheWindowDoesNotClaimALaterNumber() {
        correlator.ringing("a", start)
        assertNull(correlator.screened("+12025550101", start + 3.seconds))
    }

    @Test
    fun withheldNumberJoinsAsNoNumber() {
        correlator.screened(null, start)
        assertEquals(CallerJoin("a", null), correlator.ringing("a", start + 1.seconds))
    }

    @Test
    fun withheldNumberDoesNotLetAnOlderOneLeakIn() {
        correlator.ringing("a", start)
        assertEquals(CallerJoin("a", null), correlator.screened(null, start + 1.seconds))
        assertNull(correlator.ringing("b", start + 2.seconds))
        assertEquals(CallerJoin("b", "+12025550102"), correlator.screened("+12025550102", start + 3.seconds))
    }

    @Test
    fun numberIsUsedOnlyOnce() {
        correlator.screened("+12025550101", start)
        correlator.ringing("a", start)
        assertNull(correlator.ringing("b", start + 1.seconds))
    }

    @Test
    fun twoNumbersBeforeOneRingAreAmbiguous() {
        correlator.screened("+12025550101", start)
        correlator.screened("+12025550102", start + 1.seconds)
        assertNull(correlator.ringing("a", start + 2.seconds))
        assertNull(correlator.screened("+12025550103", start + 3.seconds))
    }

    @Test
    fun twoRingsForOneNumberAreAmbiguous() {
        correlator.ringing("a", start)
        correlator.ringing("b", start + 1.seconds)
        assertNull(correlator.screened("+12025550101", start + 2.seconds))
    }

    @Test
    fun twoCallsAtOnceNeverGetANumber() {
        correlator.ringing("a", start)
        correlator.ringing("b", start)
        assertNull(correlator.screened("+12025550101", start + 1.seconds))
        assertNull(correlator.screened("+12025550102", start + 1.seconds))
    }

    @Test
    fun aSecondCallLaterGetsItsOwnNumber() {
        correlator.screened("+12025550101", start)
        assertEquals("+12025550101", correlator.ringing("a", start)?.number)
        correlator.ended("a", start + 20.seconds)
        correlator.screened("+12025550102", start + 60.seconds)
        assertEquals(CallerJoin("b", "+12025550102"), correlator.ringing("b", start + 61.seconds))
    }

    @Test
    fun callThatEndsBeforeTheNumberArrivesNeverReceivesIt() {
        correlator.ringing("a", start)
        correlator.ended("a", start + 2.seconds)
        assertNull(correlator.screened("+12025550101", start + 3.seconds))
        assertNull(correlator.ringing("b", start + 4.seconds))
    }

    @Test
    fun aNewCallAfterTheQuietTimeGetsItsNumber() {
        correlator.ringing("a", start)
        correlator.ended("a", start + 2.seconds)
        correlator.screened("+12025550101", start + 6.seconds)
        assertEquals(CallerJoin("b", "+12025550101"), correlator.ringing("b", start + 7.seconds))
    }

    @Test
    fun endingAJoinedCallLeavesNothingBehind() {
        correlator.ringing("a", start)
        correlator.screened("+12025550101", start)
        correlator.ended("a", start + 1.seconds)
        assertNull(correlator.ringing("b", start + 2.seconds))
        assertEquals("+12025550102", correlator.screened("+12025550102", start + 3.seconds)?.number)
    }

    @Test
    fun endingAnUnknownCallChangesNothing() {
        correlator.screened("+12025550101", start)
        correlator.ended("unknown", start + 1.seconds)
        assertEquals("+12025550101", correlator.ringing("a", start + 2.seconds)?.number)
    }

    @Test
    fun theWindowIsConfigurable() {
        val short = CallerNumberCorrelator(2.seconds)
        short.screened("+12025550101", start)
        assertNull(short.ringing("a", start + 2.seconds))
    }

    @Test
    fun joinNeverPrintsTheNumber() {
        assertFalse(CallerJoin("a", "+12025550101").toString().contains("+12025550101"))
    }
}
