@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.LocalViewModelStoreOwner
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
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryCallHistory
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryDeliveryWake
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryNotificationHistory
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimarySmsHistory
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimarySourceLinks
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryTransferRoute
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_create
import io.github.yildizib.mirrorline.client.resources.account_local_welcome_description
import io.github.yildizib.mirrorline.client.resources.account_registration_details
import io.github.yildizib.mirrorline.client.resources.account_registration_verification
import io.github.yildizib.mirrorline.client.resources.account_setup_source
import io.github.yildizib.mirrorline.client.resources.account_sign_in
import io.github.yildizib.mirrorline.client.resources.account_transfer_primary
import io.github.yildizib.mirrorline.client.resources.account_welcome
import org.jetbrains.compose.resources.stringResource

private enum class LocalAccountScreen { Welcome, Registration, SignIn, IncomingTransfer }

private enum class PrimaryAccountScreen { Home, Pairing, Links, Sms, Calls, Notifications, Transfer }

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
            SignedOutAccount(accounts, sessions::use, pairing, onSource)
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
    var screen by rememberSaveable { mutableStateOf(PrimaryAccountScreen.Home) }
    if (pairing != null) PrimaryDeliveryWake(pairing, sessions::accessToken)
    if (pairing != null && screen != PrimaryAccountScreen.Home) {
        CompositionLocalProvider(LocalViewModelStoreOwner provides sessions.screens) {
            PrimaryPairingScreen(screen, pairing, sessions) { screen = PrimaryAccountScreen.Home }
        }
        return
    }
    val operation = security
    if (operation == null) {
        Heading("Your devices", "Use this Primary to approve a Source device.")
        if (pairing != null) {
            PrimaryAction("Pair a Source") { screen = PrimaryAccountScreen.Pairing }
            PrimaryAction("Manage Source links") { screen = PrimaryAccountScreen.Links }
            PrimaryAction("SMS conversations") { screen = PrimaryAccountScreen.Sms }
            PrimaryAction("Incoming calls") { screen = PrimaryAccountScreen.Calls }
            PrimaryAction("Mirrored notifications") { screen = PrimaryAccountScreen.Notifications }
            PrimaryAction("Transfer Primary") { screen = PrimaryAccountScreen.Transfer }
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
private fun PrimaryPairingScreen(
    screen: PrimaryAccountScreen,
    pairing: PairingConnections,
    sessions: SessionViewModel,
    onBack: () -> Unit,
) {
    when (screen) {
        PrimaryAccountScreen.Pairing -> {
            PairingRoute(pairing, onBack, sessions::accessToken)
        }

        PrimaryAccountScreen.Links -> {
            PrimarySourceLinks(pairing, sessions::accessToken, sessions.sessionGeneration, onBack)
        }

        PrimaryAccountScreen.Sms -> {
            PrimarySmsHistory(pairing, sessions::accessToken, onBack)
        }

        PrimaryAccountScreen.Calls -> {
            PrimaryCallHistory(pairing, sessions.accessToken(), onBack)
        }

        PrimaryAccountScreen.Notifications -> {
            PrimaryNotificationHistory(pairing, sessions::accessToken, onBack)
        }

        PrimaryAccountScreen.Transfer -> {
            PrimaryTransferRoute(
                pairing,
                onBack = { approved ->
                    onBack()
                    if (approved) sessions.restore()
                },
                accessToken = sessions::accessToken,
            )
        }

        PrimaryAccountScreen.Home -> {
            Unit
        }
    }
}

@Composable
private fun SignedOutAccount(
    accounts: LocalAccountConnections,
    onSession: (PrimarySession) -> Unit,
    pairing: PairingConnections?,
    onSource: () -> Unit,
) {
    var screen by rememberSaveable { mutableStateOf(LocalAccountScreen.Welcome) }
    var security by rememberSaveable { mutableStateOf<SecurityOperation?>(null) }
    security?.let {
        AccountSecurityRoute(it, accounts.security, { null }) { security = null }
        return
    }
    when (screen) {
        LocalAccountScreen.Welcome -> {
            LocalAccountWelcome(
                pairingAvailable = pairing != null,
                onNavigate = { screen = it },
                onSource = onSource,
                onSecurity = { security = it },
            )
        }

        LocalAccountScreen.Registration -> {
            RegistrationRoute(
                registration = accounts.registration,
                details = stringResource(Res.string.account_registration_details),
                verification = stringResource(Res.string.account_registration_verification),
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

        LocalAccountScreen.IncomingTransfer -> {
            pairing?.let { PrimaryTransferRoute(it, onBack = { screen = LocalAccountScreen.SignIn }) }
        }
    }
}

@Composable
private fun LocalAccountWelcome(
    pairingAvailable: Boolean,
    onNavigate: (LocalAccountScreen) -> Unit,
    onSource: () -> Unit,
    onSecurity: (SecurityOperation) -> Unit,
) {
    Heading(
        stringResource(Res.string.account_welcome),
        stringResource(Res.string.account_local_welcome_description),
    )
    PrimaryAction(stringResource(Res.string.account_create)) { onNavigate(LocalAccountScreen.Registration) }
    PrimaryAction(stringResource(Res.string.account_sign_in)) { onNavigate(LocalAccountScreen.SignIn) }
    if (pairingAvailable) {
        PrimaryAction(stringResource(Res.string.account_setup_source), onClick = onSource)
        PrimaryAction(stringResource(Res.string.account_transfer_primary)) {
            onNavigate(LocalAccountScreen.IncomingTransfer)
        }
    }
    SecurityActions(signedIn = false, onSelect = onSecurity)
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
