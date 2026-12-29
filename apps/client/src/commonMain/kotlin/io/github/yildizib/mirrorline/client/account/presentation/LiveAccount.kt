@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.presentation.security.title
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections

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
internal fun SecurityActions(
    signedIn: Boolean,
    onSelect: (SecurityOperation) -> Unit,
) {
    SecurityOperation.entries.filter { it.signedIn == signedIn }.forEach { operation ->
        PrimaryAction(operation.title) { onSelect(operation) }
    }
}
