@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.registration

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.presentation.AccountError
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_create
import io.github.yildizib.mirrorline.client.resources.account_email
import io.github.yildizib.mirrorline.client.resources.account_password
import io.github.yildizib.mirrorline.client.resources.account_resend_action
import io.github.yildizib.mirrorline.client.resources.account_resend_notice
import io.github.yildizib.mirrorline.client.resources.account_verify_action
import io.github.yildizib.mirrorline.client.resources.account_verify_code
import io.github.yildizib.mirrorline.client.resources.account_verify_heading
import io.github.yildizib.mirrorline.client.resources.action_back
import io.github.yildizib.mirrorline.client.resources.action_retry
import org.jetbrains.compose.resources.stringResource

@Composable
internal fun RegistrationRoute(
    registration: Registration,
    details: String,
    verification: String,
    onComplete: () -> Unit,
    onBack: () -> Unit,
) {
    val model = viewModel { RegistrationViewModel(registration) }
    val state by model.state.collectAsStateWithLifecycle()
    val back = {
        val leaveRegistration = state.step == RegistrationStep.Details
        model.reset()
        if (leaveRegistration) onBack()
    }
    NavigationBackHandler(state = rememberNavigationEventState(NavigationEventInfo.None), onBackCompleted = back)
    LaunchedEffect(state.step) {
        if (state.step == RegistrationStep.Complete) {
            model.reset()
            onComplete()
        }
    }
    key(state.step) {
        when (state.step) {
            RegistrationStep.Details -> RegistrationDetails(state, details, model::register, back)
            RegistrationStep.Verification -> VerificationScreen(state, verification, model::verify, model::resend, back)
            RegistrationStep.Complete -> Unit
        }
    }
}

@Composable
private fun RegistrationDetails(
    state: RegistrationUiState,
    details: String,
    onSubmit: (String, String) -> Unit,
    onBack: () -> Unit,
) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    val focus = LocalFocusManager.current
    val title = stringResource(Res.string.account_create)
    Heading(title, details)
    AccountField(
        stringResource(Res.string.account_email),
        email,
        { email = it },
        TextFieldOptions(KeyboardType.Email, ImeAction.Next, enabled = !state.loading, invalid = state.error != null),
    )
    AccountField(
        stringResource(Res.string.account_password),
        password,
        { password = it },
        TextFieldOptions(
            KeyboardType.Password,
            ImeAction.Done,
            enabled = !state.loading,
            invalid = state.error != null,
        ),
        onDone = {
            focus.clearFocus()
            onSubmit(email, password)
        },
    )
    SubmissionStatus(state, title) { onSubmit(email, password) }
    TextButton(onClick = onBack) { Text(stringResource(Res.string.action_back)) }
}

@Composable
private fun VerificationScreen(
    state: RegistrationUiState,
    details: String,
    onSubmit: (String) -> Unit,
    onResend: () -> Unit,
    onBack: () -> Unit,
) {
    var code by remember { mutableStateOf("") }
    val focus = LocalFocusManager.current
    Heading(stringResource(Res.string.account_verify_heading), details)
    AccountField(
        stringResource(Res.string.account_verify_code),
        code,
        { code = it },
        TextFieldOptions(KeyboardType.Number, ImeAction.Done, enabled = !state.loading, invalid = state.error != null),
        onDone = {
            focus.clearFocus()
            onSubmit(code)
        },
    )
    SubmissionStatus(state, stringResource(Res.string.account_verify_action)) { onSubmit(code) }
    TextButton(onClick = onResend, enabled = !state.loading) { Text(stringResource(Res.string.account_resend_action)) }
    TextButton(onClick = onBack) { Text(stringResource(Res.string.action_back)) }
}

@Composable
private fun SubmissionStatus(
    state: RegistrationUiState,
    action: String,
    onSubmit: () -> Unit,
) {
    val focus = LocalFocusManager.current
    AccountError(state.error?.let { stringResource(it) })
    if (state.resent) Text(stringResource(Res.string.account_resend_notice))
    if (state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
    val label = if (state.error == null) action else stringResource(Res.string.action_retry)
    PrimaryAction(label, enabled = !state.loading) {
        focus.clearFocus()
        onSubmit()
    }
}
