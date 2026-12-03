package io.github.yildizib.mirrorline.runtime

import org.junit.Assert.assertEquals
import org.junit.Test

class SmsReceiverOwnerTest {
    @Test
    fun `owners share one registration and final release flushes once`() {
        var registrations = 0
        var unregistrations = 0
        val scheduled = mutableListOf<Runnable>()
        val sent = mutableListOf<Triple<String, String, String>>()
        val owner = SmsReceiverOwner(
            register = { registrations++ },
            unregister = { unregistrations++ },
            schedule = { task, _ -> scheduled.add(task) },
            cancel = { scheduled.remove(it) },
            resolveName = { "contact:$it" },
            dispatch = { a, n, b, _ -> sent.add(Triple(a, n, b)) },
            delayMillis = 700,
        )
        val a = Any()
        val b = Any()
        owner.acquire(a)
        owner.acquire(a)
        owner.acquire(b)
        assertEquals(1, registrations)
        owner.receive("one", "a")
        val stale = scheduled.single()
        owner.receive("one", "b")
        owner.receive("two", "c")
        assertEquals(2, scheduled.size)
        owner.release(a)
        owner.release(a)
        assertEquals(0, unregistrations)
        owner.release(b)
        assertEquals(1, unregistrations)
        assertEquals(setOf(Triple("one", "contact:one", "ab"), Triple("two", "contact:two", "c")), sent.toSet())
        stale.run()
        assertEquals(2, sent.size)
        val c = Any()
        owner.acquire(c)
        owner.release(a)
        owner.receive("three", "d")
        scheduled.single().run()
        assertEquals(3, sent.size)
        owner.release(c)
        assertEquals(2, registrations)
        assertEquals(2, unregistrations)
    }

    @Test
    fun `equal but distinct token cannot release active owner`() {
        var unregisters = 0
        val owner = SmsReceiverOwner({}, { unregisters++ }, { _, _ -> }, {}, { "" }, { _, _, _, _ -> }, 700)
        val active = String(charArrayOf('x'))
        val stale = String(charArrayOf('x'))
        owner.acquire(active)
        owner.release(stale)
        assertEquals(0, unregisters)
        owner.release(active)
        assertEquals(1, unregisters)
    }

    @Test
    fun `released receiver ignores late broadcast`() {
        val tasks = mutableListOf<Runnable>()
        var sent = 0
        val owner = SmsReceiverOwner({}, {}, { task, _ -> tasks.add(task) }, { tasks.remove(it) }, { "" }, { _, _, _, _ -> sent++ }, 700)
        val key = Any()
        owner.acquire(key)
        owner.release(key)
        owner.receive("x", "late")
        assertEquals(0, sent)
        assertEquals(0, tasks.size)
    }
    @Test
    fun `server epochs isolate pending callbacks with legacy owner`() {
        val tasks = mutableListOf<Runnable>()
        val sent = mutableListOf<Pair<String, String?>>()
        var registrations = 0
        var unregistrations = 0
        val owner = SmsReceiverOwner(
            { registrations++ }, { unregistrations++ },
            { task, _ -> tasks.add(task) }, { tasks.remove(it) }, { "" },
            { _, _, body, epoch -> sent.add(body to epoch) }, 700,
        )
        val legacy = Any()
        owner.acquire(legacy)
        owner.startServer("old")
        owner.receive("x", "old")
        val stale = tasks.single()
        owner.stopServer("old")
        owner.startServer("new")
        owner.stopServer("old")
        owner.receive("x", "new")
        stale.run()
        tasks.single().run()
        assertEquals(listOf("new" to "new"), sent)
        assertEquals(1, registrations)
        owner.stopServer("new")
        assertEquals(0, unregistrations)
        owner.release(legacy)
        assertEquals(1, unregistrations)
    }

    @Test
    fun `failed registration permits retry and different active epoch conflicts`() {
        var fail = true
        val owner = SmsReceiverOwner(
            { if (fail) throw IllegalStateException() }, {}, { _, _ -> }, {},
            { "" }, { _, _, _, _ -> }, 700,
        )
        try { owner.startServer("a"); throw AssertionError() } catch (_: IllegalStateException) {}
        fail = false
        owner.startServer("a")
        owner.startServer("a")
        try { owner.startServer("b"); throw AssertionError() } catch (_: IllegalStateException) {}
        owner.stopServer("a")
        owner.startServer("b")
        owner.stopServer("b")
    }

}
