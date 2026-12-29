@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkReading
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.StatusCaptureScope
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.source_disconnect_body
import io.github.yildizib.mirrorline.client.resources.source_disconnect_failed
import io.github.yildizib.mirrorline.client.resources.source_forget_action
import io.github.yildizib.mirrorline.client.resources.source_forget_body
import io.github.yildizib.mirrorline.client.resources.source_forget_cancel
import io.github.yildizib.mirrorline.client.resources.source_forget_confirm
import io.github.yildizib.mirrorline.client.resources.source_forget_title
import io.github.yildizib.mirrorline.client.resources.source_link_forget_failed
import io.github.yildizib.mirrorline.client.resources.source_link_forgotten
import io.github.yildizib.mirrorline.client.resources.source_link_refused
import io.github.yildizib.mirrorline.client.resources.source_link_removed
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import org.jetbrains.compose.resources.stringResource

@Composable
internal fun SourceConsentRoute(
    connections: PairingConnections,
    snapshot: SourceLinkSnapshot,
    reading: SourceLinkReading? = null,
) {
    val model =
        viewModel(key = "source-consent-${snapshot.link.offer.offer.challengeId}") {
            SourceConsentViewModel(connections, snapshot, reading)
        }
    val state by model.state.collectAsStateWithLifecycle()
    LifecycleResumeEffect(model) {
        model.refresh()
        onPauseOrDispose {}
    }
    if (state.forgotten) {
        Text(stringResource(Res.string.source_link_forgotten))
        return
    }
    SourceStatusNotice(state, model)
    if (state.status != LinkStatus.Removed) {
        Button(onClick = model::refresh, enabled = !state.saving) { Text("Check link status") }
        if (state.verified && state.status == LinkStatus.Active) {
            val setup = remember(connections) { DeliveryKeySetup(connections) }
            DeliveryCheck("Check encrypted delivery") { setup.source(snapshot) }
            SourceStatusOptions(connections, state, snapshot, setup)
            SourceSmsOptions(connections, state, snapshot, setup)
            SourceCallOptions(connections, state, snapshot, setup)
            SourceNotificationOptions(connections, state, snapshot, setup)
        }
        SourceDisconnect(enabled = !state.saving, onDisconnect = model::disconnect)
        if (state.disconnectFailed) {
            Text(stringResource(Res.string.source_disconnect_failed), color = MaterialTheme.colorScheme.error)
        }
        SourceForgetControls(state, model)
    }
}

@Composable
private fun SourceStatusNotice(
    state: SourceConsentState,
    model: SourceConsentViewModel,
) {
    when (state.status) {
        LinkStatus.Active -> if (state.verified) SharingOptions(state, model)
        LinkStatus.Suspended -> Text("Source suspended. Sharing and access are paused.")
        LinkStatus.Removed -> Text(stringResource(Res.string.source_link_removed))
    }
    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
}

@Composable
private fun SourceStatusOptions(
    connections: PairingConnections,
    state: SourceConsentState,
    snapshot: SourceLinkSnapshot,
    setup: DeliveryKeySetup,
) {
    if (SharingPermission.ViewStatus !in state.saved.permissions) return
    val scope =
        StatusCaptureScope(snapshot.link.offer.offer.challengeId, state.saved.revision, state.lifecycleRevision)
    SourceDeviceStatus(connections, scope, snapshot.link.approval.validUntil) {
        try {
            setup.source(snapshot, DeliveryOperation.Status)
        } catch (_: PairingStorageException) {
            // Keep the protected sample available for the next sync.
        }
    }
    DeliveryCheck("Send encrypted device status") { setup.source(snapshot, DeliveryOperation.Status) }
}

@Composable
private fun SourceNotificationOptions(
    connections: PairingConnections,
    state: SourceConsentState,
    snapshot: SourceLinkSnapshot,
    setup: DeliveryKeySetup,
) {
    if (SharingPermission.ViewNotifications !in state.saved.permissions) return
    val controls = connections.sourceNotificationControls ?: return
    controls(
        SourceNotificationAccess(
            snapshot.link.offer.offer.challengeId,
            snapshot.link.exchange.transcript.source.deviceId,
            state.saved,
            state.lifecycleRevision,
            snapshot.link.approval.validUntil,
        ),
    )
    DeliveryCheck("Sync encrypted notifications") { setup.source(snapshot, DeliveryOperation.Notifications) }
}

@Composable
private fun SourceCallOptions(
    connections: PairingConnections,
    state: SourceConsentState,
    snapshot: SourceLinkSnapshot,
    setup: DeliveryKeySetup,
) {
    val controls = connections.sourceCallControls ?: return
    if (SharingPermission.ViewCalls !in state.saved.permissions) return
    val transcript = snapshot.link.exchange.transcript
    controls(
        SourceCallAccess(
            transcript.offer.challengeId,
            transcript.source.deviceId,
            state.saved.revision,
            state.lifecycleRevision,
            snapshot.link.approval.validUntil,
        ),
    )
    DeliveryCheck("Sync encrypted calls") { setup.source(snapshot, DeliveryOperation.Calls) }
}

@Composable
private fun SourceSmsOptions(
    connections: PairingConnections,
    state: SourceConsentState,
    snapshot: SourceLinkSnapshot,
    setup: DeliveryKeySetup,
) {
    val controls = connections.sourceSmsControls ?: return
    val permissions = state.saved.permissions
    val enabled = SmsPermission.View.sharingPermission in permissions
    val live =
        setOf(SmsPermission.Send, SmsPermission.Reply).filterTo(mutableSetOf()) {
            it.sharingPermission in permissions
        }
    val challenge = snapshot.link.offer.offer.challengeId
    controls(SourceSmsAccess(challenge, state.saved.revision, state.lifecycleRevision, enabled, live))
    if (enabled) {
        DeliveryCheck("Sync encrypted SMS") { setup.source(snapshot, DeliveryOperation.Sms) }
    }
}

@Composable
private fun SharingOptions(
    state: SourceConsentState,
    model: SourceConsentViewModel,
) {
    Text("Sharing settings", style = MaterialTheme.typography.titleMedium)
    if (state.saved.permissions.isEmpty()) Text("Source linked. No event permissions granted.")
    PermissionOptions("Data", dataPermissions, state, model::toggle)
    PermissionOptions("Actions", actionPermissions, state, model::toggle)
    Button(
        onClick = model::save,
        enabled = !state.saving && state.draft != state.saved.permissions,
    ) {
        Text("Save sharing permissions")
    }
}

@Composable
private fun SourceDisconnect(
    enabled: Boolean,
    onDisconnect: () -> Unit,
) {
    var confirm by remember { mutableStateOf(false) }
    TextButton(onClick = { confirm = true }, enabled = enabled) { Text("Disconnect Source") }
    if (confirm) {
        AlertDialog(
            onDismissRequest = { confirm = false },
            title = { Text("Disconnect this Source?") },
            text = { Text(stringResource(Res.string.source_disconnect_body)) },
            confirmButton = {
                TextButton(onClick = {
                    confirm = false
                    onDisconnect()
                }) { Text("Disconnect") }
            },
            dismissButton = { TextButton(onClick = { confirm = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun PermissionOptions(
    title: String,
    options: Map<SharingPermission, String>,
    state: SourceConsentState,
    onToggle: (SharingPermission) -> Unit,
) {
    Text(title, style = MaterialTheme.typography.titleSmall)
    options.forEach { (permission, label) ->
        val checked = permission in state.draft
        val canChange = permission != SharingPermission.DeclineCalls || checked
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(label)
            Checkbox(
                checked = checked,
                onCheckedChange = { onToggle(permission) },
                enabled = canChange && !state.saving && !state.retryRequired,
            )
        }
    }
}

private val dataPermissions =
    mapOf(
        SharingPermission.ViewSms to "View SMS",
        SharingPermission.ViewCalls to "View calls",
        SharingPermission.ViewNotifications to "View opted-in app notifications",
        SharingPermission.ViewStatus to "View battery and connection",
    )

private val actionPermissions =
    mapOf(
        SharingPermission.ReplyToSms to "Reply to SMS",
        SharingPermission.SendSms to "Send new SMS",
        SharingPermission.DeclineCalls to "Decline calls (unavailable)",
        SharingPermission.ReplyToNotifications to "Reply to opted-in app notifications",
    )

// Offered only after the server refused the link. Forgetting always waits for the user's confirmation.
@Composable
private fun SourceForgetControls(
    state: SourceConsentState,
    model: SourceConsentViewModel,
) {
    if (state.refusedByServer) Text(stringResource(Res.string.source_link_refused))
    if (state.forgetFailed) {
        Text(stringResource(Res.string.source_link_forget_failed), color = MaterialTheme.colorScheme.error)
    }
    if (state.refusedByServer) SourceForget(enabled = !state.saving, onForget = model::forget)
}

@Composable
private fun SourceForget(
    enabled: Boolean,
    onForget: () -> Unit,
) {
    var confirm by remember { mutableStateOf(false) }
    TextButton(onClick = { confirm = true }, enabled = enabled) {
        Text(stringResource(Res.string.source_forget_action))
    }
    if (confirm) {
        AlertDialog(
            onDismissRequest = { confirm = false },
            title = { Text(stringResource(Res.string.source_forget_title)) },
            text = { Text(stringResource(Res.string.source_forget_body)) },
            confirmButton = {
                TextButton(onClick = {
                    confirm = false
                    onForget()
                }) { Text(stringResource(Res.string.source_forget_confirm)) }
            },
            dismissButton = {
                TextButton(onClick = { confirm = false }) { Text(stringResource(Res.string.source_forget_cancel)) }
            },
        )
    }
}
