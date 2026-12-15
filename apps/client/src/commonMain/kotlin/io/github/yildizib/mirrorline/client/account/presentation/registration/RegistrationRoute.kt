@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.registration

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction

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
    Heading("Create account", details)
    AccountField("Email", email, { email = it }, KeyboardType.Email, !state.loading, state.error != null)
    AccountField("Password", password, { password = it }, KeyboardType.Password, !state.loading, state.error != null)
    SubmissionStatus(state, "Create account") { onSubmit(email, password) }
    TextButton(onClick = onBack) { Text("Back") }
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
    Heading("Verify your email", details)
    AccountField("Verification code", code, { code = it }, KeyboardType.Number, !state.loading, state.error != null)
    SubmissionStatus(state, "Verify email") { onSubmit(code) }
    TextButton(onClick = onResend, enabled = !state.loading) { Text("Request a new code") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
private fun SubmissionStatus(
    state: RegistrationUiState,
    action: String,
    onSubmit: () -> Unit,
) {
    val focus = LocalFocusManager.current
    state.error?.let {
        Text(it, Modifier.semantics { liveRegion = LiveRegionMode.Polite }, color = MaterialTheme.colorScheme.error)
    }
    if (state.resent) Text("If a new code can be issued, it will be sent shortly.")
    if (state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
    PrimaryAction(if (state.error == null) action else "Try again", enabled = !state.loading) {
        focus.clearFocus()
        onSubmit()
    }
}
