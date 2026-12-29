@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.presentation.login.SignInRoute
import io.github.yildizib.mirrorline.client.account.presentation.registration.RegistrationRoute
import io.github.yildizib.mirrorline.client.account.presentation.security.AccountSecurityRoute
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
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

@Composable
internal fun SignedOutAccount(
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
