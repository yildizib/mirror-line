@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import kotlinx.coroutines.delay

private const val DEMO_EMAIL = "demo@example.test"
private const val DEMO_PASSWORD = "Demo-1234"
private const val DEMO_CODE = "012345"
private const val DEMO_RESPONSE_DELAY_MILLIS = 600L

private enum class AccountScreen { Welcome, Register, Verify, Login, Home }

@Composable
internal fun AccountDemo() {
    var screen by remember { mutableStateOf(AccountScreen.Welcome) }
    val returnToWelcome = { screen = AccountScreen.Welcome }

    val backState = rememberNavigationEventState(NavigationEventInfo.None)
    NavigationBackHandler(state = backState, isBackEnabled = screen != AccountScreen.Welcome) {
        screen = if (screen == AccountScreen.Verify) AccountScreen.Register else AccountScreen.Welcome
    }

    Text("Demo · Test data only", color = MaterialTheme.colorScheme.onSurfaceVariant)
    key(screen) {
        when (screen) {
            AccountScreen.Welcome -> {
                Heading("Welcome", "Use your Primary device to view events from paired phones.")
                PrimaryAction("Create account") { screen = AccountScreen.Register }
                TextButton(onClick = { screen = AccountScreen.Login }) { Text("Sign in") }
            }

            AccountScreen.Register -> {
                CredentialsForm(
                    register = true,
                    onSuccess = { screen = AccountScreen.Verify },
                    onBack = returnToWelcome,
                )
            }

            AccountScreen.Verify -> {
                VerifyEmail(onSuccess = { screen = AccountScreen.Login }, onBack = { screen = AccountScreen.Register })
            }

            AccountScreen.Login -> {
                CredentialsForm(register = false, onSuccess = { screen = AccountScreen.Home }, onBack = returnToWelcome)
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
private fun CredentialsForm(
    register: Boolean,
    onSuccess: () -> Unit,
    onBack: () -> Unit,
) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    val title = if (register) "Create account" else "Sign in"

    Heading(title, "Try $DEMO_EMAIL with password $DEMO_PASSWORD.")
    DemoSubmission(title, onSuccess, onBack, validate = { credentialsError(email, password) }) { enabled, invalid ->
        DemoField("Email", email, { email = it }, KeyboardType.Email, enabled, invalid)
        DemoField("Password", password, { password = it }, KeyboardType.Password, enabled, invalid)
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

@Composable
private fun VerifyEmail(
    onSuccess: () -> Unit,
    onBack: () -> Unit,
) {
    var code by remember { mutableStateOf("") }
    Heading("Verify your email", "Use the demo code $DEMO_CODE. No email is sent.")
    DemoSubmission("Verify email", onSuccess, onBack, validate = {
        if (code == DEMO_CODE) null else "That code does not match. Try again."
    }) { enabled, invalid ->
        DemoField("Verification code", code, { code = it }, KeyboardType.Number, enabled, invalid)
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

@Composable
private fun DemoField(
    label: String,
    value: String,
    onChange: (String) -> Unit,
    keyboardType: KeyboardType,
    enabled: Boolean,
    invalid: Boolean,
) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        modifier = Modifier.fillMaxWidth(),
        label = { Text(label) },
        singleLine = true,
        enabled = enabled,
        isError = invalid,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        visualTransformation =
            if (keyboardType == KeyboardType.Password) PasswordVisualTransformation() else VisualTransformation.None,
    )
}

@Composable
private fun Heading(
    title: String,
    description: String,
) {
    Text(title, style = MaterialTheme.typography.headlineMedium)
    Text(description, style = MaterialTheme.typography.bodyLarge)
}

@Composable
private fun PrimaryAction(
    label: String,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    Button(onClick = onClick, modifier = Modifier.fillMaxWidth(), enabled = enabled) { Text(label) }
}
