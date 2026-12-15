@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.security

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.AccountSecurity
import io.github.yildizib.mirrorline.client.account.application.SecurityAddress
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction

@Composable
internal fun AccountSecurityRoute(
    operation: SecurityOperation,
    security: AccountSecurity,
    access: () -> String?,
    onExit: (completed: Boolean) -> Unit,
) {
    val model =
        viewModel(key = "account-security-${operation.name}") {
            AccountSecurityViewModel(security, operation, access)
        }
    val state by model.state.collectAsStateWithLifecycle()
    val exit = {
        val completed = state.step == SecurityStep.Complete
        model.reset()
        onExit(completed)
    }
    NavigationBackHandler(state = rememberNavigationEventState(NavigationEventInfo.None), onBackCompleted = exit)
    Heading(operation.title, operation.description)
    key(state.step) {
        when (state.step) {
            SecurityStep.Address -> {
                SecurityAddressForm(operation, state, model::requestCode)
            }

            SecurityStep.Code -> {
                SecurityProofForm(operation, state, model::confirm, model::resend)
            }

            SecurityStep.Complete -> {
                Text("Account security operation completed.")
                PrimaryAction("Done", onClick = exit)
            }
        }
    }
    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
    if (state.pending) LinearProgressIndicator(Modifier.fillMaxWidth())
    if (state.step != SecurityStep.Complete) TextButton(onClick = exit) { Text("Back") }
}

@Composable
private fun SecurityAddressForm(
    operation: SecurityOperation,
    state: SecurityUiState,
    onSubmit: (SecurityAddress) -> Unit,
) {
    var email by remember { mutableStateOf("") }
    var target by remember { mutableStateOf("") }
    val changeEmail = operation == SecurityOperation.ChangeEmail
    val enabled = !state.pending
    AccountField("Account email", email, { email = it }, KeyboardType.Email, enabled, false)
    if (changeEmail) AccountField("New email", target, { target = it }, KeyboardType.Email, enabled, false)
    PrimaryAction("Send verification code", enabled && email.isNotBlank() && (!changeEmail || target.isNotBlank())) {
        onSubmit(SecurityAddress(email.trim(), target.trim().takeIf { changeEmail }))
    }
}

@Composable
private fun SecurityProofForm(
    operation: SecurityOperation,
    state: SecurityUiState,
    onSubmit: (SecurityProofInput) -> Unit,
    onResend: () -> Unit,
) {
    var code by remember { mutableStateOf("") }
    var targetCode by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var newPassword by remember { mutableStateOf("") }
    val enabled = !state.pending
    Text("If this operation is available, a code will arrive by email.")
    AccountField("Current email code", code, { code = it }, KeyboardType.Number, enabled, false)
    if (operation == SecurityOperation.ChangeEmail) {
        AccountField("New email code", targetCode, { targetCode = it }, KeyboardType.Number, enabled, false)
    }
    if (operation != SecurityOperation.ResetPassword) {
        AccountField("Current password", password, { password = it }, KeyboardType.Password, enabled, false)
    }
    if (operation.needsNewPassword) {
        AccountField("New password", newPassword, { newPassword = it }, KeyboardType.Password, enabled, false)
    }
    PrimaryAction("Confirm", enabled && code.isNotBlank()) {
        onSubmit(
            SecurityProofInput(
                code,
                password.ifEmpty { null },
                newPassword.ifEmpty { null },
                targetCode.ifEmpty { null },
            ),
        )
    }
    TextButton(onClick = onResend, enabled = enabled) { Text("Request a new code") }
}

internal val SecurityOperation.title: String
    get() =
        when (this) {
            SecurityOperation.ResetPassword -> "Reset password"
            SecurityOperation.ChangePassword -> "Change password"
            SecurityOperation.ChangeEmail -> "Change email"
            SecurityOperation.DeleteAccount -> "Delete account"
            SecurityOperation.RecoverAccount -> "Recover account"
        }

private val SecurityOperation.description: String
    get() =
        when (this) {
            SecurityOperation.DeleteAccount -> "Access stops immediately. You can recover the account for 30 days."
            SecurityOperation.RecoverAccount -> "Restore access to an account you deleted within the past 30 days."
            else -> "Verify your email to confirm this security change."
        }
