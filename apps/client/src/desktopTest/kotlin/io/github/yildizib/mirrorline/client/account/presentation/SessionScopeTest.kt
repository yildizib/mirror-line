package io.github.yildizib.mirrorline.client.account.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.RestoreSession
import io.github.yildizib.mirrorline.client.account.application.SessionGateway
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.account.application.SessionStatus
import io.github.yildizib.mirrorline.client.account.application.SessionStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotSame
import kotlin.test.assertSame
import kotlin.test.assertTrue

/**
 * Screen view models (reply attempts, New SMS text) are held in memory for the signed-in account only.
 * A token refresh keeps them; sign-out and a new sign-in drop them.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SessionScopeTest {
    private val dispatcher = StandardTestDispatcher()
    private var stored: PrimarySession? = PrimarySession("access-1", "refresh-1")
    private var checkStatus = SessionStatus.Accepted

    private val refreshed = RestoreSession.Active(PrimarySession("access-2", "refresh-2"))
    private val gateway =
        object : SessionGateway {
            override suspend fun check(accessToken: String) = checkStatus

            override suspend fun refresh(refreshToken: String): RestoreSession = refreshed

            override suspend fun revoke(refreshToken: String) = SessionStatus.Accepted
        }
    private val store =
        object : SessionStore {
            override suspend fun read() = stored

            override suspend fun write(session: PrimarySession) {
                stored = session
            }

            override suspend fun clear() {
                stored = null
            }
        }

    @BeforeTest
    fun installMainDispatcher() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun restoreMainDispatcher() {
        Dispatchers.resetMain()
    }

    private class Marker : ViewModel() {
        var cleared = false

        override fun onCleared() {
            cleared = true
        }
    }

    private fun SessionViewModel.marker(): Marker =
        ViewModelProvider.create(screens, viewModelFactory { initializer { Marker() } })[Marker::class]

    @Test
    fun aTokenRefreshWithinTheSameSessionKeepsScreenState() =
        runTest(dispatcher) {
            val session = SessionViewModel(SessionLifecycle(gateway, store))
            advanceUntilIdle()
            val marker = session.marker()

            checkStatus = SessionStatus.Rejected
            session.restore()
            advanceUntilIdle()

            assertEquals("access-2", session.accessToken())
            assertSame(marker, session.marker())
            assertTrue(!marker.cleared)
        }

    @Test
    fun signingOutDropsScreenStateSoTheNextAccountCannotSeeIt() =
        runTest(dispatcher) {
            val session = SessionViewModel(SessionLifecycle(gateway, store))
            advanceUntilIdle()
            val marker = session.marker()

            session.signOut()
            advanceUntilIdle()
            session.use(PrimarySession("other-access", "other-refresh"))
            advanceUntilIdle()

            assertTrue(marker.cleared)
            assertNotSame(marker, session.marker())
        }

    @Test
    fun switchingAccountWithoutAnExplicitSignOutAlsoDropsScreenState() =
        runTest(dispatcher) {
            val session = SessionViewModel(SessionLifecycle(gateway, store))
            advanceUntilIdle()
            val marker = session.marker()

            session.use(PrimarySession("other-access", "other-refresh"))
            advanceUntilIdle()

            assertTrue(marker.cleared)
        }

    @Test
    fun aRestoreThatEndsSignedOutDropsScreenState() =
        runTest(dispatcher) {
            val session = SessionViewModel(SessionLifecycle(gateway, store))
            advanceUntilIdle()
            val marker = session.marker()

            stored = null
            session.restore()
            advanceUntilIdle()

            assertEquals(SessionScreen.SignedOut, session.state.value)
            assertTrue(marker.cleared)
            assertNotSame(marker, session.marker())
        }

    @Test
    fun aRestoreThatIsUnavailableKeepsScreenState() =
        runTest(dispatcher) {
            val session = SessionViewModel(SessionLifecycle(gateway, store))
            advanceUntilIdle()
            val marker = session.marker()

            checkStatus = SessionStatus.Unavailable
            session.restore()
            advanceUntilIdle()

            assertEquals(SessionScreen.RestoreFailed, session.state.value)
            assertSame(marker, session.marker())
            assertTrue(!marker.cleared)
        }
}
