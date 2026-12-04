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
}
