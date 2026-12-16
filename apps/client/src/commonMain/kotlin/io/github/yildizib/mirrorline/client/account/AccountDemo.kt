@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account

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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.application.RegistrationOutcome
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction
import io.github.yildizib.mirrorline.client.account.presentation.registration.RegistrationRoute
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_create
import io.github.yildizib.mirrorline.client.resources.account_demo_details
import io.github.yildizib.mirrorline.client.resources.account_demo_notice
import io.github.yildizib.mirrorline.client.resources.account_demo_verification
import io.github.yildizib.mirrorline.client.resources.account_demo_welcome_description
import io.github.yildizib.mirrorline.client.resources.account_sign_in
import io.github.yildizib.mirrorline.client.resources.account_welcome
import kotlinx.coroutines.delay
import org.jetbrains.compose.resources.stringResource

private const val DEMO_EMAIL = "demo@example.test"
private const val DEMO_PASSWORD = "Demo-1234"
private const val DEMO_CODE = "012345"
private const val DEMO_RESPONSE_DELAY_MILLIS = 600L

private enum class AccountScreen { Welcome, Register, Login, Home }

@Composable
internal fun AccountDemo() {
    var screen by rememberSaveable { mutableStateOf(AccountScreen.Welcome) }
    val returnToWelcome = { screen = AccountScreen.Welcome }

    val backState = rememberNavigationEventState(NavigationEventInfo.None)
    NavigationBackHandler(
        state = backState,
        isBackEnabled = screen == AccountScreen.Login || screen == AccountScreen.Home,
    ) {
        returnToWelcome()
    }

    Text(stringResource(Res.string.account_demo_notice), color = MaterialTheme.colorScheme.onSurfaceVariant)
    key(screen) {
        when (screen) {
            AccountScreen.Welcome -> {
                DemoWelcome(
                    onRegister = { screen = AccountScreen.Register },
                    onSignIn = { screen = AccountScreen.Login },
                )
            }

            AccountScreen.Register -> {
                RegistrationRoute(
                    registration = DemoRegistration,
                    onComplete = { screen = AccountScreen.Login },
                    onBack = returnToWelcome,
                    details = stringResource(Res.string.account_demo_details, DEMO_EMAIL, DEMO_PASSWORD),
                    verification = stringResource(Res.string.account_demo_verification, DEMO_CODE),
                )
            }

            AccountScreen.Login -> {
                DemoSignIn(onSuccess = { screen = AccountScreen.Home }, onBack = returnToWelcome)
            }

            AccountScreen.Home -> {
                Heading("Your devices", "No devices paired yet.")
                Text("Events from paired phones will appear here when pairing is available.")
                TextButton(onClick = returnToWelcome) { Text("End demo") }
            }
        }
    }
}

@Composable
private fun DemoWelcome(
    onRegister: () -> Unit,
    onSignIn: () -> Unit,
) {
    Heading(
        stringResource(Res.string.account_welcome),
        stringResource(Res.string.account_demo_welcome_description),
    )
    PrimaryAction(stringResource(Res.string.account_create), onClick = onRegister)
    TextButton(onClick = onSignIn) { Text(stringResource(Res.string.account_sign_in)) }
}

@Composable
private fun DemoSignIn(
    onSuccess: () -> Unit,
    onBack: () -> Unit,
) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }

    Heading("Sign in", "Try $DEMO_EMAIL with password $DEMO_PASSWORD.")
    DemoSubmission("Sign in", onSuccess, onBack, validate = { credentialsError(email, password) }) { enabled, invalid ->
        AccountField(
            "Email",
            email,
            { email = it },
            TextFieldOptions(KeyboardType.Email, ImeAction.Next, enabled, invalid),
        )
        AccountField(
            "Password",
            password,
            { password = it },
            TextFieldOptions(KeyboardType.Password, ImeAction.Done, enabled, invalid),
        )
    }
}

private fun credentialsError(
    email: String,
    password: String,
): String? =
    when {
        email.isBlank() || password.isBlank() -> {
            "Enter an email address and a password."
        }

        email.trim() != DEMO_EMAIL || password != DEMO_PASSWORD -> {
            "Those details do not match the demo account. Try again."
        }

        else -> {
            null
        }
    }

private object DemoRegistration : Registration {
    override suspend fun register(
        email: String,
        password: String,
    ): RegistrationOutcome {
        delay(DEMO_RESPONSE_DELAY_MILLIS)
        return if (credentialsError(email, password) == null) {
            RegistrationOutcome.Accepted
        } else {
            RegistrationOutcome.InvalidDetails
        }
    }

    override suspend fun verify(
        email: String,
        code: String,
    ): RegistrationOutcome {
        delay(DEMO_RESPONSE_DELAY_MILLIS)
        return if (code == DEMO_CODE) RegistrationOutcome.Accepted else RegistrationOutcome.InvalidCode
    }

    override suspend fun resend(email: String): RegistrationOutcome {
        delay(DEMO_RESPONSE_DELAY_MILLIS)
        return RegistrationOutcome.Accepted
    }
}

@Composable
private fun DemoSubmission(
    action: String,
    onSuccess: () -> Unit,
    onBack: () -> Unit,
    validate: () -> String?,
    fields: @Composable (enabled: Boolean, invalid: Boolean) -> Unit,
) {
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val focusManager = LocalFocusManager.current
    LaunchedEffect(loading) {
        if (loading) {
            delay(DEMO_RESPONSE_DELAY_MILLIS)
            val result = validate()
            error = result
            loading = false
            if (result == null) onSuccess()
        }
    }

    fields(!loading, error != null)
    error?.let {
        Text(it, Modifier.semantics { liveRegion = LiveRegionMode.Polite }, color = MaterialTheme.colorScheme.error)
    }
    if (loading) LinearProgressIndicator(Modifier.fillMaxWidth())
    PrimaryAction(if (error == null) action else "Try again", enabled = !loading) {
        focusManager.clearFocus()
        error = null
        loading = true
    }
    TextButton(onClick = onBack) { Text("Back") }
}
