@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.viewmodel.compose.LocalViewModelStoreOwner
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.presentation.security.AccountSecurityRoute
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingRoute
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryCallHistory
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryDeliveryWake
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryNotificationHistory
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimarySmsHistory
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimarySourceLinks
import io.github.yildizib.mirrorline.client.pairing.presentation.PrimaryTransferRoute

private enum class PrimaryAccountScreen { Home, Pairing, Links, Sms, Calls, Notifications, Transfer }

@Composable
internal fun ActiveAccount(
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
