package io.github.yildizib.mirrorline

import android.net.Uri
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class AndroidCallScreeningTest {
    private var now = Instant.parse("2026-12-29T10:00:00Z")
    private val hub = ScreenedCallerHub { now }
    private val lateNumbers = mutableListOf<String>()

    @Test
    fun incomingTelHandleGivesItsNumber() {
        assertEquals("+12025550101", screenedNumber(true, Uri.parse("tel:+12025550101")))
    }

    @Test
    fun outgoingCallsAndOtherSchemesGiveNoNumber() {
        assertNull(screenedNumber(false, Uri.parse("tel:+12025550101")))
        assertNull(screenedNumber(true, Uri.parse("sip:alice@example.com")))
        assertNull(screenedNumber(true, null))
    }

    @Test
    fun blankOrControlCharacterNumbersAreRejected() {
        assertNull(screenedNumber(true, Uri.parse("tel:")))
        assertNull(screenedNumber(true, Uri.parse("tel:%20")))
        assertNull(screenedNumber(true, Uri.parse("tel:1%0A2")))
    }

    @Test
    fun numbersAreIgnoredWhileNoSourceObserves() {
        hub.screened("+12025550101", allCallsScreened = true)
        hub.observing().use {
            assertNull(hub.ringing("a", now, lateNumbers::add))
        }
    }

    @Test
    fun numbersAreIgnoredWhenAndroidMayNotScreenEveryCall() {
        hub.observing().use {
            hub.screened("+12025550101", allCallsScreened = false)
            assertNull(hub.ringing("a", now, lateNumbers::add))
        }
    }

    @Test
    fun numberScreenedBeforeTheRingIsReturned() {
        hub.observing().use {
            hub.screened("+12025550101", allCallsScreened = true)
            now += 1.seconds
            assertEquals("+12025550101", hub.ringing("a", now, lateNumbers::add))
        }
    }

    @Test
    fun numberScreenedAfterTheRingReachesTheLateListener() {
        hub.observing().use {
            assertNull(hub.ringing("a", now, lateNumbers::add))
            now += 2.seconds
            hub.screened("+12025550101", allCallsScreened = true)
            assertEquals(listOf("+12025550101"), lateNumbers)
        }
    }

    @Test
    fun withheldNumberReachesNobody() {
        hub.observing().use {
            assertNull(hub.ringing("a", now, lateNumbers::add))
            hub.screened(null, allCallsScreened = true)
            assertEquals(emptyList<String>(), lateNumbers)
        }
    }

    @Test
    fun endedCallNoLongerHearsALateNumber() {
        hub.observing().use {
            hub.ringing("a", now, lateNumbers::add)
            hub.ended("a", now)
            hub.screened("+12025550101", allCallsScreened = true)
        }
        assertEquals(emptyList<String>(), lateNumbers)
    }

    @Test
    fun stoppingTheLastObserverForgetsEverything() {
        hub.observing().use { hub.screened("+12025550101", allCallsScreened = true) }
        hub.observing().use {
            assertNull(hub.ringing("a", now, lateNumbers::add))
        }
    }

    @Test
    fun anotherObserverKeepsTheHubActive() {
        val first = hub.observing()
        hub.observing().use { first.close() }
        hub.observing().use {
            hub.screened("+12025550101", allCallsScreened = true)
            assertEquals("+12025550101", hub.ringing("a", now, lateNumbers::add))
        }
    }
}
