package io.github.yildizib.mirrorline.client.account.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.ViewModelStoreOwner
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
    private var screenStore = ViewModelStore()

    /**
     * Holds the screen view models of the signed-in account (reply attempts, New SMS text and so on). It
     * survives a token refresh and recreation, and is dropped on sign-out and on a new sign-in, so the
     * next account never sees the previous account's drafts or outcomes.
     */
    val screens: ViewModelStoreOwner =
        object : ViewModelStoreOwner {
            override val viewModelStore: ViewModelStore get() = screenStore
        }

    init {
        restore()
    }

    fun restore() {
        run(SessionScreen.RestoreFailed) {
            when (val result = sessions.restore()) {
                is RestoreSession.Active -> showSession(result.session)
                RestoreSession.SignedOut -> endSession()
                RestoreSession.Unavailable -> SessionScreen.RestoreFailed
            }
        }
    }

    fun use(session: PrimarySession) {
        run(SessionScreen.RestoreFailed) {
            dropScreenState()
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
                dropScreenState()
                SessionScreen.SignedOut
            } else {
                SessionScreen.Active(signOutFailed = true)
            }
        }
    }

    private fun endSession(): SessionScreen {
        active = null
        dropScreenState()
        return SessionScreen.SignedOut
    }

    private fun dropScreenState() {
        screenStore.clear()
        screenStore = ViewModelStore()
    }

    override fun onCleared() {
        screenStore.clear()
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
