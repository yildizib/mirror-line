package io.github.yildizib.mirrorline.client.account.application

import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

class SessionLifecycleTest {
    private val previous = PrimarySession(accessToken = "old-access", refreshToken = "old-refresh")
    private val replacement = PrimarySession(accessToken = "new-access", refreshToken = "new-refresh")

    @Test
    fun acceptedSessionIsRestoredWithoutRefreshingOrWriting() {
        val gateway = FakeGateway(checkResult = SessionStatus.Accepted)
        val store = FakeStore(stored = previous)

        val result = restore(gateway, store)

        assertEquals(RestoreSession.Active(previous), result)
        assertEquals(listOf("old-access"), gateway.checkedAccessTokens)
        assertEquals(emptyList(), gateway.refreshedRefreshTokens)
        assertSame(previous, store.stored)
        assertEquals(0, store.writes)
    }

    @Test
    fun rejectedSessionIsReplacedByRefreshedSession() {
        val gateway =
            FakeGateway(
                checkResult = SessionStatus.Rejected,
                refreshResult = RestoreSession.Active(replacement),
            )
        val store = FakeStore(stored = previous)

        val result = restore(gateway, store)

        assertEquals(RestoreSession.Active(replacement), result)
        assertEquals(listOf("old-refresh"), gateway.refreshedRefreshTokens)
        assertSame(replacement, store.stored)
    }

    @Test
    fun rejectedSessionThatIsRefusedOnRefreshIsCleared() {
        val gateway =
            FakeGateway(
                checkResult = SessionStatus.Rejected,
                refreshResult = RestoreSession.SignedOut,
            )
        val store = FakeStore(stored = previous)

        val result = restore(gateway, store)

        assertEquals(RestoreSession.SignedOut, result)
        assertNull(store.stored)
        assertEquals(1, store.clears)
    }

    @Test
    fun unavailableServerKeepsTheStoredSession() {
        val gateway = FakeGateway(checkResult = SessionStatus.Unavailable)
        val store = FakeStore(stored = previous)

        val result = restore(gateway, store)

        assertEquals(RestoreSession.Unavailable, result)
        assertSame(previous, store.stored)
        assertEquals(0, store.clears)
        assertEquals(emptyList(), gateway.refreshedRefreshTokens)
    }

    @Test
    fun unavailableRefreshKeepsTheStoredSession() {
        val gateway =
            FakeGateway(
                checkResult = SessionStatus.Rejected,
                refreshResult = RestoreSession.Unavailable,
            )
        val store = FakeStore(stored = previous)

        val result = restore(gateway, store)

        assertEquals(RestoreSession.Unavailable, result)
        assertSame(previous, store.stored)
        assertEquals(0, store.clears)
        assertEquals(0, store.writes)
    }

    @Test
    fun missingSessionIsSignedOutWithoutContactingTheServer() {
        val gateway = FakeGateway(checkResult = SessionStatus.Accepted)
        val store = FakeStore(stored = null)

        assertEquals(RestoreSession.SignedOut, restore(gateway, store))
        assertEquals(emptyList(), gateway.checkedAccessTokens)
    }

    @Test
    fun storageReadFailureIsReportedAndNotTreatedAsSignedOut() {
        val failure = SessionStorageException(IllegalStateException("keystore locked"))
        val gateway = FakeGateway(checkResult = SessionStatus.Accepted)
        val store = FakeStore(stored = previous, readFailure = failure)

        val thrown = assertFailsWith<SessionStorageException> { restore(gateway, store) }

        assertSame(failure, thrown)
        assertEquals(emptyList(), gateway.checkedAccessTokens)
        assertEquals(0, store.clears)
    }

    @Test
    fun storageWriteFailureDuringRefreshIsReported() {
        val failure = SessionStorageException(IllegalStateException("disk full"))
        val gateway =
            FakeGateway(
                checkResult = SessionStatus.Rejected,
                refreshResult = RestoreSession.Active(replacement),
            )
        val store = FakeStore(stored = previous, writeFailure = failure)

        val thrown = assertFailsWith<SessionStorageException> { restore(gateway, store) }

        assertSame(failure, thrown)
        assertTrue(store.writeAttempts > 0)
    }

    @Test
    fun signOutClearsTheSessionOnlyAfterTheServerAcceptsRevocation() {
        val gateway = FakeGateway(revokeResult = SessionStatus.Accepted)
        val store = FakeStore(stored = previous)

        val signedOut = runWithoutSuspending { SessionLifecycle(gateway, store).signOut(previous) }

        assertTrue(signedOut)
        assertEquals(listOf("old-refresh"), gateway.revokedRefreshTokens)
        assertNull(store.stored)
        assertEquals(1, store.clears)
    }

    @Test
    fun signOutKeepsTheSessionWhenTheServerIsUnavailable() {
        val gateway = FakeGateway(revokeResult = SessionStatus.Unavailable)
        val store = FakeStore(stored = previous)

        val signedOut = runWithoutSuspending { SessionLifecycle(gateway, store).signOut(previous) }

        assertFalse(signedOut)
        assertEquals(listOf("old-refresh"), gateway.revokedRefreshTokens)
        assertSame(previous, store.stored)
        assertEquals(0, store.clears)
    }

    @Test
    fun saveStoresTheSession() {
        val store = FakeStore(stored = null)

        runWithoutSuspending { SessionLifecycle(FakeGateway(), store).save(replacement) }

        assertSame(replacement, store.stored)
        assertEquals(1, store.writes)
    }

    @Test
    fun saveStorageFailureIsReported() {
        val failure = SessionStorageException(IllegalStateException("disk full"))
        val store = FakeStore(stored = previous, writeFailure = failure)

        val thrown =
            assertFailsWith<SessionStorageException> {
                runWithoutSuspending { SessionLifecycle(FakeGateway(), store).save(replacement) }
            }

        assertSame(failure, thrown)
        assertSame(previous, store.stored)
    }

    private fun restore(
        gateway: FakeGateway,
        store: FakeStore,
    ): RestoreSession = runWithoutSuspending { SessionLifecycle(gateway, store).restore() }
}

/**
 * Runs a suspend block whose collaborators complete without suspending.
 * Any real suspension fails the test instead of hanging it.
 */
private fun <T> runWithoutSuspending(block: suspend () -> T): T {
    var outcome: Result<T>? = null
    block.startCoroutine(Continuation(EmptyCoroutineContext) { outcome = it })
    return (outcome ?: error("The test collaborators suspended.")).getOrThrow()
}

private class FakeGateway(
    private val checkResult: SessionStatus = SessionStatus.Accepted,
    private val refreshResult: RestoreSession = RestoreSession.SignedOut,
    private val revokeResult: SessionStatus = SessionStatus.Accepted,
) : SessionGateway {
    val checkedAccessTokens = mutableListOf<String>()
    val refreshedRefreshTokens = mutableListOf<String>()
    val revokedRefreshTokens = mutableListOf<String>()

    override suspend fun check(accessToken: String): SessionStatus {
        checkedAccessTokens += accessToken
        return checkResult
    }

    override suspend fun refresh(refreshToken: String): RestoreSession {
        refreshedRefreshTokens += refreshToken
        return refreshResult
    }

    override suspend fun revoke(refreshToken: String): SessionStatus {
        revokedRefreshTokens += refreshToken
        return revokeResult
    }
}

private class FakeStore(
    var stored: PrimarySession?,
    private val readFailure: Throwable? = null,
    private val writeFailure: Throwable? = null,
) : SessionStore {
    var writes = 0
    var writeAttempts = 0
    var clears = 0

    override suspend fun read(): PrimarySession? {
        readFailure?.let { throw it }
        return stored
    }

    override suspend fun write(session: PrimarySession) {
        writeAttempts++
        writeFailure?.let { throw it }
        writes++
        stored = session
    }

    override suspend fun clear() {
        clears++
        stored = null
    }
}
