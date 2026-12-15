package io.github.yildizib.mirrorline.client.account.presentation.login

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SignIn
import io.github.yildizib.mirrorline.client.account.application.SignInOutcome
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

internal data class SignInUiState(
    val loading: Boolean = false,
    val error: String? = null,
    val complete: Boolean = false,
)

internal class SignInViewModel(
    private val signIn: SignIn,
) : ViewModel() {
    private val mutableState = MutableStateFlow(SignInUiState())
    val state = mutableState.asStateFlow()
    private var request: Job? = null
    private var session: PrimarySession? = null

    fun submit(
        email: String,
        password: String,
    ) {
        if (state.value.loading || state.value.complete) return
        if (email.isBlank() || password.isBlank()) {
            mutableState.value = SignInUiState(error = "Enter an email address and a password.")
            return
        }
        mutableState.value = SignInUiState(loading = true)
        request =
            viewModelScope.launch {
                val result = signIn.signIn(email.trim(), password)
                mutableState.value = toState(result)
            }
    }

    fun reset() {
        request?.cancel()
        session = null
        mutableState.value = SignInUiState()
    }

    fun takeSession(): PrimarySession? {
        val completed = session
        reset()
        return completed
    }

    private fun toState(result: SignInOutcome): SignInUiState =
        when (result) {
            is SignInOutcome.Accepted -> {
                session = result.session
                SignInUiState(complete = true)
            }

            SignInOutcome.Rejected -> {
                SignInUiState(error = "Could not sign in. Check your verified email and password.")
            }

            SignInOutcome.ApprovalRequired -> {
                SignInUiState(error = "Another device is already Primary. Approval is required to switch.")
            }

            is SignInOutcome.RateLimited -> {
                SignInUiState(error = "Please wait ${result.retryAfterSeconds} seconds before trying again.")
            }

            SignInOutcome.Unavailable -> {
                SignInUiState(error = "The service is unavailable. Please try again.")
            }
        }
}
