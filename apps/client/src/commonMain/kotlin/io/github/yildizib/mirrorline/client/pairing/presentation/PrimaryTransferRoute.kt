@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel

@Composable
internal fun PrimaryTransferRoute(
    connections: PairingConnections,
    onBack: (Boolean) -> Unit,
    accessToken: (() -> String?)? = null,
) {
    val incoming = accessToken == null
    val model =
        viewModel(key = if (incoming) "incoming-primary" else "outgoing-primary") {
            PrimaryTransferViewModel(connections)
        }
    val state by model.state.collectAsStateWithLifecycle()
    Text(if (incoming) "Become the Primary" else "Transfer this Primary")
    when {
        incoming -> IncomingPrimaryControls(state, model::createRequest)
        state.approved -> Text("Transfer approved. Sign in on the new Primary.")
        else -> ApproveTransfer(connections, model, state) { model.approve(accessToken?.invoke()) }
    }
    state.error?.let { Text(it) }
    TextButton(onClick = { onBack(state.approved) }) { Text(if (state.approved) "Done" else "Back") }
}

@Composable
private fun IncomingPrimaryControls(
    state: PrimaryTransferState,
    onCreate: () -> Unit,
) {
    Text("Copy this request to the current Primary. Once it approves, sign in here.")
    state.review?.let { Text("Compare on both devices: $it") }
    state.code?.let { code -> SelectionContainer { Text(code) } }
    Button(onClick = onCreate, enabled = !state.pending) { Text("Generate transfer request") }
}

@Composable
private fun ApproveTransfer(
    connections: PairingConnections,
    model: PrimaryTransferViewModel,
    state: PrimaryTransferState,
    onApprove: () -> Unit,
) {
    var code by remember { mutableStateOf("") }
    var reviewedCode by remember { mutableStateOf<String?>(null) }
    var authenticating by remember { mutableStateOf(false) }
    if (authenticating) {
        connections.deviceConfirmation.Request {
            authenticating = false
            if (it) onApprove()
        }
    }
    OutlinedTextField(
        value = code,
        onValueChange = { code = it },
        enabled = !state.pending && !authenticating,
        label = { Text("New Primary transfer request") },
        singleLine = true,
    )
    Button(onClick = {
        reviewedCode = code
        model.review(code)
    }, enabled = code.isNotBlank() && !state.pending) { Text("Review request") }
    if (state.review != null && reviewedCode == code) {
        Text("Compare on both devices: ${state.review}")
        Text("Approval signs this device out. Existing Source links stay linked.")
        Button(onClick = { authenticating = true }, enabled = !state.pending) { Text("Approve transfer") }
    }
}
