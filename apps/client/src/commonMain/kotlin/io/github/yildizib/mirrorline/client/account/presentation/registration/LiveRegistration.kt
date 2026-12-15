@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation.registration

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction

private enum class LocalAccountScreen { Welcome, Registration, Verified }

@Composable
internal fun LiveRegistration(registration: Registration) {
    var screen by rememberSaveable { mutableStateOf(LocalAccountScreen.Welcome) }
    Text("Local account test")
    when (screen) {
        LocalAccountScreen.Welcome -> {
            Heading("Welcome", "Create a test account to verify the connection to the local server.")
            PrimaryAction("Create account") { screen = LocalAccountScreen.Registration }
        }

        LocalAccountScreen.Registration -> {
            RegistrationRoute(
                registration = registration,
                details = "Enter the email address for your MirrorLine Primary account.",
                verification = "Enter the six-digit code sent to your email address.",
                onComplete = { screen = LocalAccountScreen.Verified },
                onBack = { screen = LocalAccountScreen.Welcome },
            )
        }

        LocalAccountScreen.Verified -> {
            Heading("Email verified", "Account registration is complete. Sign-in is not available yet.")
            PrimaryAction("Back to welcome") { screen = LocalAccountScreen.Welcome }
        }
    }
}
