package io.github.yildizib.mirrorline.runtime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class IncomingCallCorrelationTest {
    @Test
    fun `delayed terminal retains original token after next incoming ring`() {
        var next = 0
        val owner = IncomingCallCorrelation { "token-${++next}" }
        val ringA = owner.begin()
        val terminalA = owner.finish()
        val ringB = owner.begin()
        val emitted = listOf(ringA, ringB, terminalA)
        assertEquals(listOf("token-1", "token-2", "token-1"), emitted)
        assertNotEquals(terminalA, owner.activeToken())
        assertEquals(ringB, owner.activeToken())
    }

    @Test
    fun `finish captures same ringing token once and no token exists for outgoing`() {
        val owner = IncomingCallCorrelation { "incoming" }
        assertNull(owner.activeToken())
        assertNull(owner.finish())
        val ring = owner.begin()
        assertEquals(ring, owner.activeToken())
        assertEquals(ring, owner.finish())
        assertNull(owner.activeToken())
        assertNull(owner.finish())
    }

    @Test
    fun `invalidation removes active identity without changing captured value`() {
        val owner = IncomingCallCorrelation { "opaque" }
        val captured = owner.begin()
        owner.invalidate()
        assertNull(owner.activeToken())
        assertNull(owner.finish())
        assertEquals("opaque", captured)
    }

    @Test
    fun `production tokens are nonempty and distinct`() {
        val owner = IncomingCallCorrelation()
        val first = owner.begin()
        val second = owner.begin()
        assertTrue(first.isNotBlank())
        assertNotEquals(first, second)
    }
    @Test
    fun `posted A callback retains A when B starts on same service`() {
        var next = 0
        val correlation = IncomingCallCorrelation { "token-${++next}" }
        val fence = IncomingCallDispatchFence()
        val messages = mutableListOf<Pair<String, String?>>()
        val a = correlation.begin()
        messages.add("RINGING" to a)
        val terminalA = correlation.finish()
        val delayed = fence.guard { messages.add("MISSED" to terminalA) }
        val b = correlation.begin()
        messages.add("RINGING" to b)
        delayed()
        assertEquals(
            listOf("RINGING" to a, "RINGING" to b, "MISSED" to a),
            messages,
        )
    }

    @Test
    fun `destroyed service cannot run already posted callback after replacement`() {
        val old = IncomingCallCorrelation { "old" }
        val oldFence = IncomingCallDispatchFence()
        val events = mutableListOf<String>()
        old.begin()
        val oldTerminal = old.finish()
        val queued = oldFence.guard { events.add(oldTerminal!!) }
        oldFence.close()
        val replacement = IncomingCallCorrelation { "new" }
        val replacementFence = IncomingCallDispatchFence()
        val newToken = replacement.begin()
        replacementFence.guard { events.add(newToken) }()
        queued()
        assertEquals(listOf("new"), events)
        assertNotEquals(oldTerminal, newToken)
    }
}
