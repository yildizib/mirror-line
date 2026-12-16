package io.github.yildizib.mirrorline.client.account.presentation.login

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SignIn
import io.github.yildizib.mirrorline.client.account.application.SignInOutcome
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_missing_credentials
import io.github.yildizib.mirrorline.client.resources.account_service_unavailable
import io.github.yildizib.mirrorline.client.resources.sign_in_approval_required
import io.github.yildizib.mirrorline.client.resources.sign_in_rejected
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.jetbrains.compose.resources.StringResource

/** A sign-in error as a resource and its arguments. The screen turns it into text in the current language. */
internal sealed interface SignInError {
    data class Message(
        val text: StringResource,
    ) : SignInError

    data class RetryAfterSeconds(
        val seconds: Long,
    ) : SignInError
}

internal data class SignInUiState(
    val loading: Boolean = false,
    val error: SignInError? = null,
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
            mutableState.value = SignInUiState(error = SignInError.Message(Res.string.account_missing_credentials))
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
                SignInUiState(error = SignInError.Message(Res.string.sign_in_rejected))
            }

            SignInOutcome.ApprovalRequired -> {
                SignInUiState(error = SignInError.Message(Res.string.sign_in_approval_required))
            }

            is SignInOutcome.RateLimited -> {
                SignInUiState(error = SignInError.RetryAfterSeconds(result.retryAfterSeconds))
            }

            SignInOutcome.Unavailable -> {
                SignInUiState(error = SignInError.Message(Res.string.account_service_unavailable))
            }
        }
}
