@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission

@Composable
internal fun SourceConsentRoute(
    connections: PairingConnections,
    session: SourceConsentSession,
) {
    val model =
        viewModel(key = "source-consent-${session.offer.offer.challengeId}") {
            SourceConsentViewModel(connections, session)
        }
    val state by model.state.collectAsStateWithLifecycle()
    Text("Sharing settings", style = MaterialTheme.typography.titleMedium)
    if (state.saved.permissions.isEmpty()) Text("Source linked. No event permissions granted.")
    PermissionOptions("Data", dataPermissions, state, model::toggle)
    PermissionOptions("Actions", actionPermissions, state, model::toggle)
    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
    Button(
        onClick = model::save,
        enabled = !state.saving && state.draft != state.saved.permissions,
    ) {
        Text("Save sharing permissions")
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
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(label)
            Checkbox(
                checked = permission in state.draft,
                onCheckedChange = { onToggle(permission) },
                enabled = !state.saving && !state.retryRequired,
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
        SharingPermission.DeclineCalls to "Decline calls",
        SharingPermission.ReplyToNotifications to "Reply to opted-in app notifications",
    )
