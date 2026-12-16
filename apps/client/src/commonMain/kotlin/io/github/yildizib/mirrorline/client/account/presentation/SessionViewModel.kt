package io.github.yildizib.mirrorline.client.account.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.RestoreSession
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

internal sealed interface SessionScreen {
    data object Checking : SessionScreen

    data object SignedOut : SessionScreen

    data object RestoreFailed : SessionScreen

    data class Active(
        val signOutFailed: Boolean = false,
    ) : SessionScreen
}

internal class SessionViewModel(
    private val sessions: SessionLifecycle,
) : ViewModel() {
    private val mutableState = MutableStateFlow<SessionScreen>(SessionScreen.Checking)
    val state = mutableState.asStateFlow()
    private val mutableGeneration = MutableStateFlow(0L)

    /**
     * Changes when a session starts, ends or is replaced by sign-in. A token refresh of the same
     * session keeps the value, so per-session screens keep their rows across refresh.
     */
    val sessionGeneration: StateFlow<Long> = mutableGeneration.asStateFlow()
    private var operation: Job? = null
    private var active: PrimarySession? = null

    init {
        restore()
    }

    fun restore() {
        run(SessionScreen.RestoreFailed) {
            when (val result = sessions.restore()) {
                is RestoreSession.Active -> showSession(result.session)
                RestoreSession.SignedOut -> endSession { SessionScreen.SignedOut }
                RestoreSession.Unavailable -> SessionScreen.RestoreFailed
            }
        }
    }

    fun use(session: PrimarySession) {
        run(SessionScreen.RestoreFailed) {
            sessions.save(session)
            endSession { showSession(session) }
        }
    }

    fun accessToken(): String? = active?.accessToken

    fun signOut() {
        val session = active ?: return
        run(SessionScreen.Active(signOutFailed = true)) {
            if (sessions.signOut(session)) {
                endSession { SessionScreen.SignedOut }
            } else {
                SessionScreen.Active(signOutFailed = true)
            }
        }
    }

    private fun showSession(session: PrimarySession): SessionScreen {
        if (active == null) mutableGeneration.update { it + 1 }
        active = session
        return SessionScreen.Active()
    }

    private inline fun endSession(next: () -> SessionScreen): SessionScreen {
        active = null
        mutableGeneration.update { it + 1 }
        return next()
    }

    private fun run(
        onStorageFailure: SessionScreen,
        transition: suspend () -> SessionScreen,
    ) {
        if (operation?.isActive == true) return
        mutableState.value = SessionScreen.Checking
        operation =
            viewModelScope.launch {
                mutableState.value =
                    try {
                        transition()
                    } catch (_: SessionStorageException) {
                        onStorageFailure
                    }
            }
    }
}
