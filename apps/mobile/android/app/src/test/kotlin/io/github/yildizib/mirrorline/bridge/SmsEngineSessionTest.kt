package io.github.yildizib.mirrorline.bridge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SmsEngineSessionTest {
    @Test
    fun replacementWithdrawsOldGrantAndFencesLateCallbacks() {
        val stopped = mutableListOf<String>()
        val sessions = SmsEngineSession(stopped::add)
        val old = Any()
        val replacement = Any()
        sessions.attach(old)
        sessions.start(old, sessions.generation(), "old") {}
        sessions.attach(replacement)
        sessions.start(replacement, sessions.generation(), "new") {}
        sessions.detach(old)
        sessions.restart(old)
        sessions.stopped(old, "new")
        assertFalse(sessions.isCurrent(old))
        assertTrue(sessions.isCurrent(replacement))
        assertEquals(listOf("old"), stopped)
        sessions.detach(replacement)
        sessions.attach(old)
        assertFalse(sessions.start(old, sessions.generation(), "late") {})
        assertEquals(listOf("old", "new"), stopped)
    }

    @Test
    fun restartDisarmsAndStaleStopDoesNotWithdrawNewGrant() {
        val stopped = mutableListOf<String>()
        val sessions = SmsEngineSession(stopped::add)
        val engine = Any()
        sessions.attach(engine)
        val generation = sessions.generation()
        sessions.start(engine, generation, "old") {}
        sessions.restart(engine)
        var called = false
        assertFalse(sessions.start(engine, generation, "late") { called = true })
        assertFalse(sessions.start(engine, sessions.generation(), "late") { called = true })
        sessions.attach(engine)
        assertFalse(sessions.start(engine, sessions.generation(), "late") { called = true })
        assertFalse(called)
        val replacement = Any()
        sessions.attach(replacement)
        assertTrue(sessions.start(replacement, sessions.generation(), "new") { called = true })
        sessions.detach(engine)
        sessions.attach(engine)
        assertFalse(sessions.start(engine, sessions.generation(), "late") {})
        sessions.attach(replacement)
        sessions.detach(replacement)
        assertTrue(called)
        assertEquals(listOf("old", "new"), stopped)
    }

    @Test
    fun explicitStopAndRepeatedAttachDoNotWithdrawTwice() {
        val stopped = mutableListOf<String>()
        val sessions = SmsEngineSession(stopped::add)
        val engine = Any()
        sessions.attach(engine)
        sessions.start(engine, sessions.generation(), "grant") {}
        sessions.attach(engine)
        sessions.stopped(engine, "grant")
        sessions.detach(engine)
        assertTrue(stopped.isEmpty())
    }
}
