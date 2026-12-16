@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.login

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SignIn
import io.github.yildizib.mirrorline.client.account.presentation.AccountError
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_email
import io.github.yildizib.mirrorline.client.resources.account_password
import io.github.yildizib.mirrorline.client.resources.account_sign_in
import io.github.yildizib.mirrorline.client.resources.action_back
import io.github.yildizib.mirrorline.client.resources.sign_in_description
import io.github.yildizib.mirrorline.client.resources.sign_in_rate_limited
import org.jetbrains.compose.resources.pluralStringResource
import org.jetbrains.compose.resources.stringResource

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
    val submit = {
        focus.clearFocus()
        onSubmit(email, password)
    }
    val invalid = state.error != null
    Heading(stringResource(Res.string.account_sign_in), stringResource(Res.string.sign_in_description))
    AccountField(
        stringResource(Res.string.account_email),
        email,
        { email = it },
        TextFieldOptions(KeyboardType.Email, ImeAction.Next, enabled = !state.loading, invalid = invalid),
    )
    AccountField(
        stringResource(Res.string.account_password),
        password,
        { password = it },
        TextFieldOptions(KeyboardType.Password, ImeAction.Done, enabled = !state.loading, invalid = invalid),
        onDone = submit,
    )
    AccountError(state.error?.let { signInErrorText(it) })
    if (state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
    PrimaryAction(stringResource(Res.string.account_sign_in), enabled = !state.loading, onClick = submit)
    TextButton(onClick = onBack) { Text(stringResource(Res.string.action_back)) }
}

@Composable
private fun signInErrorText(error: SignInError): String =
    when (error) {
        is SignInError.Message -> {
            stringResource(error.text)
        }

        is SignInError.RetryAfterSeconds -> {
            val seconds = error.seconds.toInt()
            pluralStringResource(Res.plurals.sign_in_rate_limited, seconds, error.seconds)
        }
    }
