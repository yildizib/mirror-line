@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.login

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SignIn
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction

@Composable
internal fun SignInRoute(
    signIn: SignIn,
    onSession: (PrimarySession) -> Unit,
    onBack: () -> Unit,
) {
    val model = viewModel { SignInViewModel(signIn) }
    val state by model.state.collectAsStateWithLifecycle()
    val back = {
        model.reset()
        onBack()
    }
    NavigationBackHandler(state = rememberNavigationEventState(NavigationEventInfo.None), onBackCompleted = back)
    LaunchedEffect(state.complete) {
        if (state.complete) model.takeSession()?.let(onSession)
    }
    SignInScreen(state, model::submit, back)
}

@Composable
private fun SignInScreen(
    state: SignInUiState,
    onSubmit: (String, String) -> Unit,
    onBack: () -> Unit,
) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    val focus = LocalFocusManager.current
    Heading("Sign in", "Use your verified account to continue.")
    AccountField("Email", email, { email = it }, KeyboardType.Email, !state.loading, state.error != null)
    AccountField("Password", password, { password = it }, KeyboardType.Password, !state.loading, state.error != null)
    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
    if (state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
    PrimaryAction("Sign in", enabled = !state.loading) {
        focus.clearFocus()
        onSubmit(email, password)
    }
    TextButton(onClick = onBack) { Text("Back") }
}
