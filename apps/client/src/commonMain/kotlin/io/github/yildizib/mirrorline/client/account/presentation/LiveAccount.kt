@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.presentation.login.SignInRoute
import io.github.yildizib.mirrorline.client.account.presentation.registration.RegistrationRoute
import io.github.yildizib.mirrorline.client.account.presentation.security.AccountSecurityRoute
import io.github.yildizib.mirrorline.client.account.presentation.security.title
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingRoute
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimarySourceLinks

private enum class LocalAccountScreen { Welcome, Registration, SignIn }

@Composable
internal fun LiveAccount(
    accounts: LocalAccountConnections,
    pairing: PairingConnections?,
    onSource: () -> Unit,
) {
    val sessions = viewModel { SessionViewModel(accounts.session) }
    val state by sessions.state.collectAsStateWithLifecycle()
    Text("Local account test")
    when (val session = state) {
        SessionScreen.Checking -> {
            LinearProgressIndicator(Modifier.fillMaxWidth())
        }

        SessionScreen.SignedOut -> {
            SignedOutAccount(accounts, sessions::use, onSource.takeIf { pairing != null })
        }

        SessionScreen.RestoreFailed -> {
            Heading("Session check unavailable", "Connect to the local server and try again.")
            PrimaryAction("Retry session check", onClick = sessions::restore)
        }

        is SessionScreen.Active -> {
            ActiveAccount(accounts, sessions, session, pairing)
        }
    }
}

@Composable
private fun ActiveAccount(
    accounts: LocalAccountConnections,
    sessions: SessionViewModel,
    session: SessionScreen.Active,
    pairing: PairingConnections?,
) {
    var security by rememberSaveable { mutableStateOf<SecurityOperation?>(null) }
    var pairingOpen by rememberSaveable { mutableStateOf(false) }
    var linksOpen by rememberSaveable { mutableStateOf(false) }
    if (pairingOpen && pairing != null) {
        PairingRoute(pairing, onBack = { pairingOpen = false }, accessToken = sessions::accessToken)
        return
    }
    if (linksOpen && pairing != null) {
        PrimarySourceLinks(pairing, sessions::accessToken) { linksOpen = false }
        return
    }
    val operation = security
    if (operation == null) {
        Heading("Your devices", "Use this Primary to approve a Source device.")
        if (pairing != null) {
            PrimaryAction("Pair a Source") { pairingOpen = true }
            PrimaryAction("Manage Source links") { linksOpen = true }
        }
        if (session.signOutFailed) Text("Could not finish signing out. Try again.")
        SecurityActions(signedIn = true) { security = it }
        PrimaryAction("Sign out", onClick = sessions::signOut)
    } else {
        AccountSecurityRoute(operation, accounts.security, sessions::accessToken) { completed ->
            security = null
            if (completed) sessions.restore()
        }
    }
}

@Composable
private fun SignedOutAccount(
    accounts: LocalAccountConnections,
    onSession: (PrimarySession) -> Unit,
    onSource: (() -> Unit)?,
) {
    var screen by rememberSaveable { mutableStateOf(LocalAccountScreen.Welcome) }
    var security by rememberSaveable { mutableStateOf<SecurityOperation?>(null) }
    security?.let {
        AccountSecurityRoute(it, accounts.security, { null }) { security = null }
        return
    }
    when (screen) {
        LocalAccountScreen.Welcome -> {
            Heading("Welcome", "Create a test account to verify the connection to the local server.")
            PrimaryAction("Create account") { screen = LocalAccountScreen.Registration }
            PrimaryAction("Sign in") { screen = LocalAccountScreen.SignIn }
            if (onSource != null) PrimaryAction("Set up as a Source", onClick = onSource)
            SecurityActions(signedIn = false) { security = it }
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
                onSession = onSession,
                onBack = { screen = LocalAccountScreen.Welcome },
            )
        }
    }
}

@Composable
private fun SecurityActions(
    signedIn: Boolean,
    onSelect: (SecurityOperation) -> Unit,
) {
    SecurityOperation.entries.filter { it.signedIn == signedIn }.forEach { operation ->
        PrimaryAction(operation.title) { onSelect(operation) }
    }
}
