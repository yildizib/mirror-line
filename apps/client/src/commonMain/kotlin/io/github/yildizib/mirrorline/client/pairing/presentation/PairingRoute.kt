@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Button
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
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
import io.github.yildizib.mirrorline.pairing.domain.ManualPairingCode

@Composable
internal fun PairingRoute(
    connections: PairingConnections,
    onBack: () -> Unit,
    accessToken: (() -> String?)? = null,
) {
    val source = accessToken == null
    val model =
        viewModel(key = if (source) "source-pairing" else "primary-pairing") {
            PairingViewModel(connections, accessToken)
        }
    val state by model.state.collectAsStateWithLifecycle()
    val sourceLink = model.sourceLink
    Text(if (source) "Set up as a Source" else "Pair a Source", style = MaterialTheme.typography.headlineSmall)
    when {
        sourceLink != null -> SourceConsentRoute(connections, sourceLink, model.sourceReading)
        state.linked -> Text("Source linked. No event permissions granted.")
        state.offer == null -> PairingEntry(connections, model, state.pending, source)
        else -> PairingComparison(connections, model, state, source)
    }
    PairingActions(model, state, onBack)
}

@Composable
private fun PairingActions(
    model: PairingViewModel,
    state: PairingUiState,
    onBack: () -> Unit,
) {
    if (state.pending) LinearProgressIndicator()
    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
    if (state.offer != null && !state.linked) {
        TextButton(onClick = model::reset, enabled = !state.pending) { Text("Start again") }
    }
    TextButton(onClick = {
        model.reset()
        onBack()
    }) { Text(if (state.linked) "Done" else "Back") }
}

@Composable
private fun PairingEntry(
    connections: PairingConnections,
    model: PairingViewModel,
    pending: Boolean,
    source: Boolean,
) {
    if (source) {
        Button(onClick = model::startSource, enabled = !pending) { Text("Generate pairing QR") }
    } else {
        if (!pending) connections.qr.Scan(model::readQr)
        ManualCodeEntry(pending, model::readManual)
    }
}

@Composable
private fun ManualCodeEntry(
    pending: Boolean,
    onSubmit: (String) -> Unit,
) {
    var code by remember { mutableStateOf("") }
    OutlinedTextField(
        value = code,
        onValueChange = { code = it },
        label = { Text("Pairing code (XXXX-XXXX)") },
        singleLine = true,
        enabled = !pending,
    )
    Button(onClick = { onSubmit(code) }, enabled = !pending && ManualPairingCode.normalize(code) != null) {
        Text("Use pairing code")
    }
}

@Composable
private fun PairingComparison(
    connections: PairingConnections,
    model: PairingViewModel,
    state: PairingUiState,
    source: Boolean,
) {
    val comparison = state.comparison
    if (comparison != null) {
        ComparedCode(model, state, comparison, source)
    } else if (source) {
        Text("Scan this QR on your Primary within three minutes.")
        state.offer?.let { connections.qr.Show(it) }
        state.manualCode?.let { Text("Manual pairing code: $it") }
    }
    Button(onClick = model::refresh, enabled = !state.pending) { Text("Check pairing status") }
}

@Composable
private fun ComparedCode(
    model: PairingViewModel,
    state: PairingUiState,
    comparison: String,
    source: Boolean,
) {
    Text("Compare this code on both devices", style = MaterialTheme.typography.titleMedium)
    Text(comparison, style = MaterialTheme.typography.headlineMedium)
    if (!source) state.sourceDevice?.let { Text("${it.model} · Android ${it.androidVersion}") }
    if (source && !state.sourceConfirmed) {
        Button(onClick = model::confirmSource, enabled = !state.pending) { Text("Codes match on Source") }
    }
    if (!source && state.readyToApprove) {
        Button(onClick = model::approve, enabled = !state.pending) { Text("Codes match — approve Source") }
    }
}
