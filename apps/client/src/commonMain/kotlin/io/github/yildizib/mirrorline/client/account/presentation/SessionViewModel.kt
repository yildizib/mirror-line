package io.github.yildizib.mirrorline.client.account.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.RestoreSession
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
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
    private var operation: Job? = null
    private var active: PrimarySession? = null

    init {
        restore()
    }

    fun restore() {
        run(SessionScreen.RestoreFailed) {
            when (val result = sessions.restore()) {
                is RestoreSession.Active -> showSession(result.session)
                RestoreSession.SignedOut -> SessionScreen.SignedOut
                RestoreSession.Unavailable -> SessionScreen.RestoreFailed
            }
        }
    }

    fun use(session: PrimarySession) {
        run(SessionScreen.RestoreFailed) {
            sessions.save(session)
            showSession(session)
        }
    }

    fun accessToken(): String? = active?.accessToken

    fun signOut() {
        val session = active ?: return
        run(SessionScreen.Active(signOutFailed = true)) {
            if (sessions.signOut(session)) {
                active = null
                SessionScreen.SignedOut
            } else {
                SessionScreen.Active(signOutFailed = true)
            }
        }
    }

    private fun showSession(session: PrimarySession): SessionScreen {
        active = session
        return SessionScreen.Active()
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
