@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.presentation.login.SignInRoute
import io.github.yildizib.mirrorline.client.account.presentation.registration.RegistrationRoute

private enum class LocalAccountScreen { Welcome, Registration, SignIn }

@Composable
internal fun LiveAccount(accounts: LocalAccountConnections) {
    var screen by rememberSaveable { mutableStateOf(LocalAccountScreen.Welcome) }
    var session by remember { mutableStateOf<PrimarySession?>(null) }
    Text("Local account test")
    if (session != null) {
        Heading("Your devices", "No devices paired yet.")
        return
    }
    when (screen) {
        LocalAccountScreen.Welcome -> {
            Heading("Welcome", "Create a test account to verify the connection to the local server.")
            PrimaryAction("Create account") { screen = LocalAccountScreen.Registration }
            PrimaryAction("Sign in") { screen = LocalAccountScreen.SignIn }
        }

        LocalAccountScreen.Registration -> {
            RegistrationRoute(
                registration = accounts.registration,
                details = "Enter the email address for your MirrorLine Primary account.",
                verification = "Enter the six-digit code sent to your email address.",
                onComplete = { screen = LocalAccountScreen.SignIn },
                onBack = { screen = LocalAccountScreen.Welcome },
            )
        }

        LocalAccountScreen.SignIn -> {
            SignInRoute(
                signIn = accounts.signIn,
                onSession = { session = it },
                onBack = { screen = LocalAccountScreen.Welcome },
            )
        }
    }
}
