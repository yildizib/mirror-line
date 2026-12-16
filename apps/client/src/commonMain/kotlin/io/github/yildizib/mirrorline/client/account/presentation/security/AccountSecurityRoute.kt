@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.security

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.AccountSecurity
import io.github.yildizib.mirrorline.client.account.application.SecurityAddress
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.presentation.AccountError
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions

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
    AccountError(state.error)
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
    val canSubmit = enabled && email.isNotBlank() && (!changeEmail || target.isNotBlank())
    val submit = { onSubmit(SecurityAddress(email.trim(), target.trim().takeIf { changeEmail })) }
    val focus = LocalFocusManager.current
    val done = keyboardDone(focus, canSubmit && !operation.revokesAuthority, submit)
    // Done goes on the last field: the only field, or the new email when two are shown.
    AccountField(
        "Account email",
        email,
        { email = it },
        TextFieldOptions(KeyboardType.Email, nextOrDone(!changeEmail), enabled),
        onDone = done.takeIf { !changeEmail },
    )
    if (changeEmail) {
        AccountField(
            "New email",
            target,
            { target = it },
            TextFieldOptions(KeyboardType.Email, ImeAction.Done, enabled),
            done,
        )
    }
    PrimaryAction("Send verification code", canSubmit, submit)
}

/** Values typed on the code step. Kept outside the field composables so the form can submit them. */
private class ProofDraft {
    var code by mutableStateOf("")
    var targetCode by mutableStateOf("")
    var password by mutableStateOf("")
    var newPassword by mutableStateOf("")
}

@Composable
private fun SecurityProofForm(
    operation: SecurityOperation,
    state: SecurityUiState,
    onSubmit: (SecurityProofInput) -> Unit,
    onResend: () -> Unit,
) {
    val draft = remember { ProofDraft() }
    val enabled = !state.pending
    val canSubmit = enabled && draft.code.isNotBlank()
    val submit = {
        onSubmit(
            SecurityProofInput(
                draft.code,
                draft.password.ifEmpty { null },
                draft.newPassword.ifEmpty { null },
                draft.targetCode.ifEmpty { null },
            ),
        )
    }
    Text("If this operation is available, a code will arrive by email.")
    val focus = LocalFocusManager.current
    ProofFields(operation, draft, enabled, keyboardDone(focus, canSubmit && !operation.revokesAuthority, submit))
    PrimaryAction("Confirm", canSubmit, submit)
    TextButton(onClick = onResend, enabled = enabled) { Text("Request a new code") }
}

/** Fields in display order. Done goes on the last one shown; Next moves focus through the others. */
@Composable
private fun ProofFields(
    operation: SecurityOperation,
    draft: ProofDraft,
    enabled: Boolean,
    done: () -> Unit,
) {
    val hasTargetCode = operation == SecurityOperation.ChangeEmail
    val hasPassword = operation != SecurityOperation.ResetPassword
    val hasNewPassword = operation.needsNewPassword
    AccountField(
        "Current email code",
        draft.code,
        { draft.code = it },
        TextFieldOptions(KeyboardType.Number, nextOrDone(!hasTargetCode && !hasPassword && !hasNewPassword), enabled),
        onDone = done.takeIf { !hasTargetCode && !hasPassword && !hasNewPassword },
    )
    if (hasTargetCode) {
        AccountField(
            "New email code",
            draft.targetCode,
            { draft.targetCode = it },
            TextFieldOptions(KeyboardType.Number, ImeAction.Next, enabled),
        )
    }
    if (hasPassword) {
        AccountField(
            "Current password",
            draft.password,
            { draft.password = it },
            TextFieldOptions(KeyboardType.Password, nextOrDone(!hasNewPassword), enabled),
            onDone = done.takeIf { !hasNewPassword },
        )
    }
    if (hasNewPassword) {
        AccountField(
            "New password",
            draft.newPassword,
            { draft.newPassword = it },
            TextFieldOptions(KeyboardType.Password, ImeAction.Done, enabled),
            done,
        )
    }
}

private fun nextOrDone(last: Boolean): ImeAction = if (last) ImeAction.Done else ImeAction.Next

/** Done always closes the keyboard. It submits only when the form is complete and the operation allows it. */
private fun keyboardDone(
    focus: FocusManager,
    submits: Boolean,
    submit: () -> Unit,
): () -> Unit =
    {
        focus.clearFocus()
        if (submits) submit()
    }

/**
 * Deleting an account ends it, and a password reset revokes the account's authority, so linked Sources then need a
 * new pairing. Done on the keyboard only closes the keyboard for these; the explicit button sends the request.
 */
private val SecurityOperation.revokesAuthority: Boolean
    get() = this == SecurityOperation.DeleteAccount || this == SecurityOperation.ResetPassword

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
