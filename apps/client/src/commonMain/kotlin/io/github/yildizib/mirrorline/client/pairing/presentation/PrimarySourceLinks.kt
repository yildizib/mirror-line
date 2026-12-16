@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.primary_link_removed_body
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlinx.coroutines.flow.StateFlow
import org.jetbrains.compose.resources.stringResource

private const val SOURCE_ID_SUFFIX = 8

private data class LinkAction(
    val source: SourceLink,
    val status: LinkStatus,
)

@Composable
internal fun PrimarySourceLinks(
    connections: PairingConnections,
    accessToken: () -> String?,
    sessionGeneration: StateFlow<Long>,
    onBack: () -> Unit,
) {
    val model = viewModel { PrimarySourceLinksViewModel(connections, accessToken, sessionGeneration) }
    val state by model.state.collectAsStateWithLifecycle()
    var request by remember { mutableStateOf<LinkAction?>(null) }
    LaunchedEffect(model) { model.refresh() }
    Text("Source devices")
    if (state.links.isEmpty() && !state.pending) Text("No linked Source devices.")
    val setup = remember(connections) { DeliveryKeySetup(connections) }
    state.links.forEach { source ->
        SourceLinkControls(source, !state.pending) { request = LinkAction(source, it) }
        if (source.status == LinkStatus.Active) {
            androidx.compose.runtime.key(source.challengeId) {
                DeliveryCheck("Check encrypted delivery") { setup.primary(accessToken(), source.challengeId) }
                DeliveryCheck("Sync encrypted delivery") {
                    setup.primary(accessToken(), source.challengeId, receive = true)
                }
                PrimaryDeviceStatus(connections, accessToken, source)
                val operations = connections.smsPendingOperations
                if (connections.primarySmsTransport != null && operations != null) {
                    NewSmsControl(source.challengeId, operations) {
                        accessToken()?.let { setup.primarySmsTransport(it, source.challengeId, SmsPermission.Send) }
                    }
                }
            }
        }
    }
    request?.let { pending ->
        ConfirmLinkAction(connections, pending, onDismiss = { request = null }) {
            model.change(pending.source, pending.status)
        }
    }
    state.error?.let { Text(it) }
    Button(onClick = model::refresh, enabled = !state.pending) { Text("Refresh devices") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
private fun SourceLinkControls(
    link: SourceLink,
    enabled: Boolean,
    onChange: (LinkStatus) -> Unit,
) {
    Text("Source ${link.sourceDeviceId.takeLast(SOURCE_ID_SUFFIX)} · ${link.status.name}")
    val suspended = link.status == LinkStatus.Suspended
    TextButton(enabled = enabled, onClick = { onChange(if (suspended) LinkStatus.Active else LinkStatus.Suspended) }) {
        Text(if (suspended) "Resume Source" else "Suspend Source")
    }
    TextButton(enabled = enabled, onClick = { onChange(LinkStatus.Removed) }) { Text("Remove Source") }
}

@Composable
private fun ConfirmLinkAction(
    connections: PairingConnections,
    action: LinkAction,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    var authenticating by remember(action) { mutableStateOf(false) }
    if (authenticating) {
        connections.deviceConfirmation.Request { confirmed ->
            if (confirmed) onConfirm()
            onDismiss()
        }
    } else {
        AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text("Confirm Source link change") },
            text = {
                Text(
                    when (action.status) {
                        LinkStatus.Removed -> stringResource(Res.string.primary_link_removed_body)
                        LinkStatus.Suspended -> "Sharing and access stop until you resume this Source."
                        LinkStatus.Active -> "Resume sharing under the Source's saved permissions."
                    },
                )
            },
            confirmButton = { TextButton(onClick = { authenticating = true }) { Text("Confirm") } },
            dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
        )
    }
}
