package io.github.yildizib.mirrorline.client.account.presentation.security

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.AccountSecurity
import io.github.yildizib.mirrorline.client.account.application.SecurityAddress
import io.github.yildizib.mirrorline.client.account.application.SecurityConfirmation
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.application.SecurityOutcome
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

internal enum class SecurityStep { Address, Code, Complete }

internal data class SecurityUiState(
    val step: SecurityStep = SecurityStep.Address,
    val pending: Boolean = false,
    val error: String? = null,
)

internal class AccountSecurityViewModel(
    private val security: AccountSecurity,
    private val operation: SecurityOperation,
    private val accessToken: () -> String?,
) : ViewModel() {
    private val mutableState = MutableStateFlow(SecurityUiState())
    val state = mutableState.asStateFlow()
    private var address: SecurityAddress? = null
    private var job: Job? = null

    fun requestCode(target: SecurityAddress) {
        if (state.value.pending) return
        address = target
        submit(SecurityStep.Code) { security.requestCode(operation, target, accessToken()) }
    }

    fun resend() {
        address?.let(::requestCode)
    }

    fun confirm(proofs: SecurityProofInput) {
        val target = address ?: return
        val request =
            SecurityConfirmation(target, proofs.currentPassword, proofs.newPassword, proofs.code, proofs.newCode)
        submit(SecurityStep.Complete) { security.confirm(operation, request, accessToken()) }
    }

    fun reset() {
        job?.cancel()
        address = null
        mutableState.value = SecurityUiState()
    }

    private fun submit(
        next: SecurityStep,
        action: suspend () -> SecurityOutcome,
    ) {
        val current = state.value
        if (current.pending) return
        mutableState.value = current.copy(pending = true, error = null)
        job =
            viewModelScope.launch {
                val result = action()
                mutableState.value =
                    if (result == SecurityOutcome.Accepted) {
                        SecurityUiState(step = next)
                    } else {
                        current.copy(pending = false, error = result.message())
                    }
            }
    }
}

internal class SecurityProofInput(
    val code: String,
    val currentPassword: String?,
    val newPassword: String?,
    val newCode: String?,
)

private fun SecurityOutcome.message(): String =
    when (this) {
        SecurityOutcome.Rejected -> "Could not confirm the operation. Check the details and codes."
        SecurityOutcome.RateLimited -> "Too many requests. Wait before trying again."
        SecurityOutcome.Unavailable -> "The service is unavailable. Please try again."
        SecurityOutcome.Accepted -> error("Successful requests do not have an error message.")
    }
