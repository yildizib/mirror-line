@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.foundation.layout.Box
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsSim

@Composable
internal fun PrimarySmsHistory(
    connections: PairingConnections,
    accessToken: () -> String?,
    onBack: () -> Unit,
) {
    val setup = remember(connections) { DeliveryKeySetup(connections) }
    val token = accessToken()
    var foreground by remember { mutableStateOf(false) }
    var refresh by remember { mutableIntStateOf(0) }
    var conversations by remember(connections, token) { mutableStateOf<List<SmsConversation>?>(null) }
    var loading by remember { mutableStateOf(true) }
    LifecycleResumeEffect(connections) {
        foreground = true
        onPauseOrDispose {
            foreground = false
            conversations = null
        }
    }
    LaunchedEffect(token, refresh, foreground) {
        if (!foreground) return@LaunchedEffect
        loading = true
        conversations = null
        conversations =
            try {
                token?.let { setup.smsHistoryScopes(it) }?.let { connections.deliveryEvents.smsConversations(it) }
            } catch (_: PairingStorageException) {
                null
            }
        loading = false
    }
    Text("SMS conversations")
    when (val loaded = conversations) {
        null -> Text(if (loading) "Checking SMS access…" else "SMS history is unavailable.")
        else -> if (foreground) SmsConversationList(loaded)
    }
    TextButton(onClick = { refresh++ }, enabled = !loading) { Text("Refresh SMS history") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
fun SmsConversationList(conversations: List<SmsConversation>) {
    var source by remember(conversations) { mutableStateOf<String?>(null) }
    var sim by remember(conversations) { mutableStateOf<SmsSim?>(null) }
    val sources = conversations.map { it.sourceId }.distinct()
    val sims = conversations.map { it.sim }.distinct()
    HistoryFilter("Source", sources, source, { it.takeLast(FILTER_ID_SUFFIX) }) { source = it }
    HistoryFilter("SIM", sims, sim, ::simLabel) { sim = it }
    val visible = conversations.filter { (source == null || it.sourceId == source) && (sim == null || it.sim == sim) }
    if (visible.isEmpty()) Text("No SMS conversations match.")
    for (conversation in visible) {
        Text(conversation.peerAddress ?: "Unknown sender", modifier = Modifier.testTag("sms-sender"))
        Text("Source ${conversation.sourceId.takeLast(FILTER_ID_SUFFIX)} · ${simLabel(conversation.sim)}")
    }
}

@Composable
private fun <T : Any> HistoryFilter(
    label: String,
    options: List<T>,
    selected: T?,
    describe: (T) -> String,
    onSelected: (T?) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Button(onClick = { expanded = true }, enabled = options.isNotEmpty()) {
            Text("$label filter: ${selected?.let(describe) ?: "All"}")
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            for (option in listOf(null) + options) {
                DropdownMenuItem(
                    text = { Text(option?.let(describe) ?: "All") },
                    onClick = {
                        onSelected(option)
                        expanded = false
                    },
                )
            }
        }
    }
}

private const val FILTER_ID_SUFFIX = 8

private fun simLabel(sim: SmsSim): String = "SIM slot ${sim.slot + 1} · ${sim.activationId.takeLast(FILTER_ID_SUFFIX)}"
