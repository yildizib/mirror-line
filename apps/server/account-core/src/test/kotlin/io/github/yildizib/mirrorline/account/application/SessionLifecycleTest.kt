package io.github.yildizib.mirrorline.account.application

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

class SessionLifecycleTest {
    private var now = Instant.parse("2026-12-15T10:00:00Z")
    private val store = LifecycleFixture(SessionHashes("access", "refresh", now + 1.hours, now + 90.days))
    private var issued = 0
    private val tokens = SessionTokens { IssuedSessionToken("secret-${++issued}", "hash-$issued") }
    private val lifecycle = SessionLifecycle(store, tokens) { now }

    @Test
    fun `refresh replaces both hashes even when the access token has expired`() {
        assertTrue(lifecycle.accepts("access"))
        now += 1.hours
        assertFalse(lifecycle.accepts("access"))
        val renewed = assertNotNull(lifecycle.refresh("refresh"))
        assertEquals(now + 1.hours, renewed.accessExpiresAt)
        assertEquals(now + 90.days, renewed.refreshExpiresAt)
        assertNull(lifecycle.refresh("refresh"))
        assertTrue(lifecycle.accepts("hash-1"))
    }

    @Test
    fun `revoked sessions cannot access refresh or revoke again`() {
        assertTrue(lifecycle.revoke("refresh"))
        assertFalse(lifecycle.accepts("access"))
        assertFalse(lifecycle.revoke("refresh"))
        assertNull(lifecycle.refresh("refresh"))
    }

    @Test
    fun `expired refresh tokens cannot renew a session`() {
        now += 90.days
        assertNull(lifecycle.refresh("refresh"))
        assertFalse(lifecycle.revoke("refresh"))
        assertFalse(lifecycle.revoke("other"))
    }
}

private class LifecycleFixture(
    private var hashes: SessionHashes,
) : SessionLifecycleStore {
    private var revokedAt: Instant? = null

    override fun lock(
        tokenHash: String,
        kind: SessionTokenKind,
    ): ActiveSession? {
        val expected = if (kind == SessionTokenKind.Access) hashes.access else hashes.refresh
        return if (tokenHash == expected) ActiveSession(1, hashes, revokedAt) else null
    }

    override fun rotate(
        accountId: Long,
        hashes: SessionHashes,
    ) {
        this.hashes = hashes
    }

    override fun revoke(
        accountId: Long,
        at: Instant,
    ) {
        revokedAt = at
    }
}
