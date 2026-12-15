package io.github.yildizib.mirrorline.account.application

import io.github.yildizib.mirrorline.account.domain.SignInBackoff
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

class PrimarySignInTest {
    private val now = Instant.parse("2026-12-15T10:00:00Z")
    private val store = SessionFixture()
    private var issued = 0
    private val passwords = PrimaryPasswordCheck { password, hash -> password == "Good-123" && hash == "hash" }
    private val tokens = SessionTokens { IssuedSessionToken("token-${++issued}", "hash-$issued") }
    private val login = PrimarySignIn(store, passwords, tokens) { now }

    @Test
    fun `first verified login returns tokens and stores only their hashes and expiry`() {
        store.account = SignInAccount(1, "hash", true, null)
        val result = assertIs<SignInResult.SignedIn>(login.signIn("a@example.test", "Good-123", "first"))
        assertEquals("token-1", result.credentials.accessToken)
        assertEquals("token-2", result.credentials.refreshToken)
        assertEquals(now + 1.hours, store.hashes?.accessExpiresAt)
        assertEquals(now + 90.days, store.hashes?.refreshExpiresAt)
        assertEquals("hash-1", store.hashes?.access)
        assertEquals("hash-2", store.hashes?.refresh)
    }

    @Test
    fun `invalid credentials and unverified accounts cannot create sessions`() {
        assertEquals(SignInResult.Rejected, login.signIn("a@example.test", "Good-123", "first"))
        store.account = SignInAccount(1, "hash", false, null)
        assertEquals(SignInResult.Rejected, login.signIn("a@example.test", "Good-123", "first"))
        store.account = SignInAccount(1, "hash", true, null)
        assertEquals(SignInResult.Rejected, login.signIn("a@example.test", "wrong", "first"))
        assertNull(store.hashes)
    }

    @Test
    fun `a second installation cannot replace Primary without approval`() {
        store.account = SignInAccount(1, "hash", true, "first")
        assertEquals(SignInResult.PrimaryApprovalRequired, login.signIn("a@example.test", "Good-123", "other"))
        assertNull(store.hashes)
        assertIs<SignInResult.SignedIn>(login.signIn("a@example.test", "Good-123", "first"))
    }

    @Test
    fun `backoff grows then caps without locking permanently`() {
        assertEquals(listOf(0L, 30L, 60L, 300L, 900L, 900L), (0..5).map(SignInBackoff::secondsAfterFailure))
    }
}

private class SessionFixture : PrimarySessions {
    var account: SignInAccount? = null
    var hashes: SessionHashes? = null

    override fun findForSignIn(email: String): SignInAccount? = account

    override fun replace(
        accountId: Long,
        installationId: String,
        hashes: SessionHashes,
    ) {
        this.hashes = hashes
    }
}
