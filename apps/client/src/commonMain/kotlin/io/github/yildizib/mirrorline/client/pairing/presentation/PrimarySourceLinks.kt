@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.pairing_source_link_expired
import io.github.yildizib.mirrorline.client.resources.pairing_source_link_expired_next_step
import io.github.yildizib.mirrorline.client.resources.primary_link_change_cancel
import io.github.yildizib.mirrorline.client.resources.primary_link_change_confirm
import io.github.yildizib.mirrorline.client.resources.primary_link_change_not_confirmed
import io.github.yildizib.mirrorline.client.resources.primary_link_change_title
import io.github.yildizib.mirrorline.client.resources.primary_link_removed_body
import io.github.yildizib.mirrorline.client.resources.primary_link_resumed_body
import io.github.yildizib.mirrorline.client.resources.primary_link_suspended_body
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
    val model =
        viewModel { PrimarySourceLinksViewModel(connections.links, connections.keys, accessToken, sessionGeneration) }
    val state by model.state.collectAsStateWithLifecycle()
    var request by remember { mutableStateOf<LinkAction?>(null) }
    LaunchedEffect(model) { model.refresh() }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { model.onResume() }
    Text("Source devices")
    if (state.links.isEmpty() && !state.pending) Text("No linked Source devices.")
    val setup = remember(connections) { DeliveryKeySetup(connections) }
    state.rows.forEach { (source, display) ->
        SourceLinkControls(source, display, !state.pending) { request = LinkAction(source, it) }
        if (display == SourceLinkDisplay.Active) {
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
        ConfirmLinkAction(
            connections,
            pending,
            onDismiss = { request = null },
            onNotConfirmed = model::confirmationDeclined,
        ) { model.change(pending.source, pending.status) }
    }
    LinkChangeFeedback(state)
    Button(onClick = model::refresh, enabled = !state.pending) { Text("Refresh devices") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
private fun LinkChangeFeedback(state: PrimaryLinksState) {
    state.error?.let { Text(it) }
    if (state.confirmationDeclined) Text(stringResource(Res.string.primary_link_change_not_confirmed))
}

@Composable
private fun SourceLinkControls(
    link: SourceLink,
    display: SourceLinkDisplay,
    enabled: Boolean,
    onChange: (LinkStatus) -> Unit,
) {
    val source =
        link.device?.let { "${it.model} · Android ${it.androidVersion}" }
            ?: "Source ${link.sourceDeviceId.takeLast(SOURCE_ID_SUFFIX)}"
    if (display == SourceLinkDisplay.Expired) {
        Text(
            "$source · ${stringResource(Res.string.pairing_source_link_expired)}",
            color = MaterialTheme.colorScheme.error,
        )
        Text(stringResource(Res.string.pairing_source_link_expired_next_step))
    } else {
        Text("$source · ${link.status.name}")
    }
    if (display.allowsSuspendAndResume) {
        val suspended = link.status == LinkStatus.Suspended
        val target = if (suspended) LinkStatus.Active else LinkStatus.Suspended
        TextButton(enabled = enabled, onClick = { onChange(target) }) {
            Text(if (suspended) "Resume Source" else "Suspend Source")
        }
    }
    TextButton(enabled = enabled, onClick = { onChange(LinkStatus.Removed) }) { Text("Remove Source") }
}

@Composable
private fun ConfirmLinkAction(
    connections: PairingConnections,
    action: LinkAction,
    onDismiss: () -> Unit,
    onNotConfirmed: () -> Unit,
    onConfirm: () -> Unit,
) {
    var authenticating by remember(action) { mutableStateOf(false) }
    if (authenticating) {
        connections.deviceConfirmation.Request { confirmed ->
            if (confirmed) onConfirm() else onNotConfirmed()
            onDismiss()
        }
    } else {
        AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text(stringResource(Res.string.primary_link_change_title)) },
            text = {
                Text(
                    when (action.status) {
                        LinkStatus.Removed -> stringResource(Res.string.primary_link_removed_body)
                        LinkStatus.Suspended -> stringResource(Res.string.primary_link_suspended_body)
                        LinkStatus.Active -> stringResource(Res.string.primary_link_resumed_body)
                    },
                )
            },
            confirmButton = {
                TextButton(onClick = { authenticating = true }) {
                    Text(stringResource(Res.string.primary_link_change_confirm))
                }
            },
            dismissButton = {
                TextButton(onClick = onDismiss) { Text(stringResource(Res.string.primary_link_change_cancel)) }
            },
        )
    }
}
