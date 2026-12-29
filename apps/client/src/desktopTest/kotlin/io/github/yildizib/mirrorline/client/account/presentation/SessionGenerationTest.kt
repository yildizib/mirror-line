package io.github.yildizib.mirrorline.client.account.presentation

import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.RestoreSession
import io.github.yildizib.mirrorline.client.account.application.SessionGateway
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.account.application.SessionStatus
import io.github.yildizib.mirrorline.client.account.application.SessionStore
import io.github.yildizib.mirrorline.client.pairing.presentation.awaitSourceValue
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

// The session generation changes on sign-in, sign-out and session end. A token refresh of the same
// session keeps it, so the Source list keeps its rows across refresh and drops them when a session ends.
class SessionGenerationTest {
    @Test
    fun tokenRefreshOfTheSameSessionKeepsTheGeneration() {
        val store = SessionGenerationStore(PrimarySession("access-old", "refresh-old"))
        val gateway = SessionGenerationGateway(check = SessionStatus.Rejected, refreshed = "access-new")
        val model = SessionViewModel(SessionLifecycle(gateway, store))
        awaitActive(model)
        val generation = model.sessionGeneration.value

        model.restore()

        awaitSourceValue({ model.state.value }) { it is SessionScreen.Active }
        assertEquals("access-new", model.accessToken())
        assertEquals(generation, model.sessionGeneration.value, "a token refresh is not a new session")
    }

    @Test
    fun signOutEndsTheGenerationAndSignInStartsANewOne() {
        val store = SessionGenerationStore(PrimarySession("access-a", "refresh-a"))
        val gateway = SessionGenerationGateway(check = SessionStatus.Accepted, refreshed = "unused")
        val model = SessionViewModel(SessionLifecycle(gateway, store))
        awaitActive(model)
        val before = model.sessionGeneration.value

        model.signOut()
        awaitSourceValue({ model.state.value }) { it == SessionScreen.SignedOut }
        val afterSignOut = model.sessionGeneration.value
        assertTrue(afterSignOut > before, "sign-out ends the session")

        model.use(PrimarySession("access-b", "refresh-b"))
        awaitSourceValue({ model.state.value }) { it is SessionScreen.Active }
        assertTrue(model.sessionGeneration.value > afterSignOut, "sign-in starts a new session")
    }

    private fun awaitActive(model: SessionViewModel) {
        awaitSourceValue({ model.state.value }) { it is SessionScreen.Active || it == SessionScreen.SignedOut }
    }
}

private class SessionGenerationStore(
    private var session: PrimarySession?,
) : SessionStore {
    override suspend fun read(): PrimarySession? = session

    override suspend fun write(session: PrimarySession) {
        this.session = session
    }

    override suspend fun clear() {
        session = null
    }
}

private class SessionGenerationGateway(
    private val check: SessionStatus,
    private val refreshed: String,
) : SessionGateway {
    override suspend fun check(accessToken: String): SessionStatus = check

    override suspend fun refresh(refreshToken: String): RestoreSession =
        RestoreSession.Active(PrimarySession(refreshed, "refresh-$refreshed"))

    override suspend fun revoke(refreshToken: String): SessionStatus = SessionStatus.Accepted
}
