package io.github.yildizib.mirrorline.client.account.presentation.registration

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.application.RegistrationOutcome
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_invalid_code
import io.github.yildizib.mirrorline.client.resources.account_invalid_details
import io.github.yildizib.mirrorline.client.resources.account_missing_credentials
import io.github.yildizib.mirrorline.client.resources.account_rate_limited
import io.github.yildizib.mirrorline.client.resources.account_service_unavailable
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.jetbrains.compose.resources.StringResource

internal enum class RegistrationStep { Details, Verification, Complete }

internal data class RegistrationUiState(
    val step: RegistrationStep = RegistrationStep.Details,
    val loading: Boolean = false,
    val error: StringResource? = null,
    val resent: Boolean = false,
)

internal class RegistrationViewModel(
    private val registration: Registration,
) : ViewModel() {
    private val mutableState = MutableStateFlow(RegistrationUiState())
    val state = mutableState.asStateFlow()
    private var request: Job? = null
    private var email = ""

    fun register(
        address: String,
        password: String,
    ) {
        if (state.value.loading || state.value.step != RegistrationStep.Details) return
        if (address.isBlank() || password.isBlank()) {
            mutableState.value = RegistrationUiState(error = Res.string.account_missing_credentials)
            return
        }
        email = address.trim()
        submit(RegistrationStep.Verification) { registration.register(email, password) }
    }

    fun verify(code: String) {
        if (state.value.step != RegistrationStep.Verification) return
        submit(RegistrationStep.Complete) { registration.verify(email, code) }
    }

    fun resend() {
        if (state.value.step != RegistrationStep.Verification) return
        submit(RegistrationStep.Verification) { registration.resend(email) }
    }

    fun reset() {
        request?.cancel()
        email = ""
        mutableState.value = RegistrationUiState()
    }

    private fun submit(
        next: RegistrationStep,
        operation: suspend () -> RegistrationOutcome,
    ) {
        val current = state.value
        if (current.loading) return
        mutableState.value = current.copy(loading = true, error = null, resent = false)
        request =
            viewModelScope.launch {
                val result = operation()
                if (result == RegistrationOutcome.Accepted) {
                    mutableState.value = RegistrationUiState(step = next, resent = next == current.step)
                } else {
                    mutableState.value = current.copy(error = result.errorMessage(), resent = false)
                }
            }
    }
}

private fun RegistrationOutcome.errorMessage(): StringResource =
    when (this) {
        RegistrationOutcome.InvalidDetails -> Res.string.account_invalid_details
        RegistrationOutcome.InvalidCode -> Res.string.account_invalid_code
        RegistrationOutcome.RateLimited -> Res.string.account_rate_limited
        RegistrationOutcome.Unavailable -> Res.string.account_service_unavailable
        RegistrationOutcome.Accepted -> error("A successful registration has no error message.")
    }
