@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private class LoadedSmsHistory(
    val scopes: List<SmsHistoryScope>,
    val page: SmsHistoryPage,
)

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
    var history by remember(connections, token) { mutableStateOf<LoadedSmsHistory?>(null) }
    var loading by remember { mutableStateOf(true) }
    LifecycleResumeEffect(connections) {
        foreground = true
        onPauseOrDispose {
            foreground = false
            history = null
        }
    }
    LaunchedEffect(token, refresh, foreground) {
        if (!foreground) return@LaunchedEffect
        loading = true
        history = null
        history = token?.let { loadSmsHistory(connections, setup, it) }
        loading = false
    }
    Text("SMS conversations")
    if (foreground) connections.smsNotificationAccess?.invoke()
    when (val loaded = history) {
        null -> {
            Text(if (loading) "Checking SMS access…" else "SMS history is unavailable.")
        }

        else -> {
            if (foreground) {
                val replyTransport = setup.replyTransport(accessToken)
                HistoryContent(connections, loaded, replyTransport, onRetentionSaved = { refresh++ }) { page ->
                    history = LoadedSmsHistory(loaded.scopes, page)
                }
            }
        }
    }
    TextButton(onClick = { refresh++ }, enabled = !loading) { Text("Refresh SMS history") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
private fun HistoryContent(
    connections: PairingConnections,
    loaded: LoadedSmsHistory,
    replyTransport: suspend (String) -> VerifiedPrimarySmsTransport?,
    onRetentionSaved: () -> Unit,
    onUpdated: (SmsHistoryPage) -> Unit,
) {
    val delivery = connections.deliveryEvents
    RetentionOptions(connections, loaded.page.retention, onRetentionSaved)
    if (!SmsPrivacyControl(delivery, loaded.scopes, loaded.page.privacy, onUpdated)) return
    if (loaded.page.privacy == SmsPrivacy.NewSmsOnly) {
        Text(if (loaded.page.newSmsCount == 0) "No new SMS" else "New SMS: ${loaded.page.newSmsCount}")
        return
    }
    connections.smsContactAccess?.invoke(onRetentionSaved)
    SmsConversationList(
        loaded.page.conversations,
        onMarkRead = { conversation -> onUpdated(delivery.markSmsRead(loaded.scopes, conversation)) },
        draftControl = { conversation -> ConversationDraft(connections, loaded.scopes, conversation, replyTransport) },
    ) { query -> delivery.smsConversations(loaded.scopes, query).conversations }
}

@Composable
private fun ConversationDraft(
    connections: PairingConnections,
    scopes: List<SmsHistoryScope>,
    conversation: SmsConversation,
    replyTransport: suspend (String) -> VerifiedPrimarySmsTransport?,
) {
    val store = connections.smsDrafts
    val peer = conversation.peerAddress
    val scope = scopes.singleOrNull { it.sourceId == conversation.sourceId }
    if (store != null && peer != null && scope != null) {
        val draft = SmsDraftKey(scope, SmsConversationKey(conversation.sourceId, conversation.sim, peer))
        val operations = connections.smsPendingOperations
        val reply =
            conversation.latestIncomingMessageId?.let { id ->
                operations?.let { SmsDraftReply(id, operations) { replyTransport(scope.challengeId) } }
            }
        key(draft) { SmsDraftControl(store, draft, reply) }
    }
}

private suspend fun loadSmsHistory(
    connections: PairingConnections,
    setup: DeliveryKeySetup,
    token: String,
): LoadedSmsHistory? =
    try {
        setup.smsHistoryScopes(token)?.let { scopes ->
            LoadedSmsHistory(scopes, connections.deliveryEvents.smsConversations(scopes))
        }
    } catch (_: PairingStorageException) {
        null
    }

@Composable
private fun RetentionOptions(
    connections: PairingConnections,
    selected: SmsHistoryRetention,
    onSaved: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var failed by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    if (saving) {
        Text("Saving SMS retention…")
        return
    }
    HistoryFilter(
        "SMS retention",
        SmsHistoryRetention.entries,
        selected,
        SmsHistoryRetention::label,
    ) { value ->
        if (value != null && value != selected) {
            saving = true
            scope.launch {
                try {
                    connections.deliveryEvents.setSmsHistoryRetention(value)
                    onSaved()
                } catch (_: PairingStorageException) {
                    failed = true
                } finally {
                    saving = false
                }
            }
        }
    }
    if (failed) Text("Could not save SMS history retention.")
}

@Composable
fun SmsConversationList(
    conversations: List<SmsConversation>,
    onMarkRead: (suspend (SmsConversation) -> Unit)? = null,
    draftControl: (@Composable (SmsConversation) -> Unit)? = null,
    search: suspend (String) -> List<SmsConversation>,
) {
    var source by remember { mutableStateOf<String?>(null) }
    var sim by remember { mutableStateOf<SmsSim?>(null) }
    val sources = conversations.map { it.sourceId }.distinct()
    val sims = conversations.map { it.sim }.distinct()
    val matches = SmsSearch(conversations, search)
    HistoryFilter("Source filter", listOf(null) + sources, source, { it.takeLast(FILTER_ID_SUFFIX) }) { source = it }
    HistoryFilter("SIM filter", listOf(null) + sims, sim, ::simLabel) { sim = it }
    val visible =
        matches?.filter {
            (source == null || it.sourceId == source) && (sim == null || it.sim == sim)
        } ?: return
    if (visible.isEmpty()) Text("No SMS conversations match.")
    for (conversation in visible) {
        Text(conversation.peerAddress ?: "Unknown sender", modifier = Modifier.testTag("sms-sender"))
        conversation.preview?.let { Text(it) }
        Text("Source ${conversation.sourceId.takeLast(FILTER_ID_SUFFIX)} · ${simLabel(conversation.sim)}")
        if (onMarkRead != null) ConversationReadControl(conversation, onMarkRead)
        draftControl?.invoke(conversation)
    }
}

@Composable
private fun ConversationReadControl(
    conversation: SmsConversation,
    onMarkRead: suspend (SmsConversation) -> Unit,
) {
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    if (conversation.unreadMessageIds.isEmpty()) {
        Text("Read")
    } else {
        Text("Unread")
        TextButton(
            enabled = !busy,
            onClick = {
                busy = true
                failed = false
                scope.launch {
                    try {
                        onMarkRead(conversation)
                    } catch (_: PairingStorageException) {
                        failed = true
                    } finally {
                        busy = false
                    }
                }
            },
        ) { Text("Mark as read") }
        if (failed) Text("Could not mark this conversation as read.")
    }
}

@Composable
private fun SmsSearch(
    conversations: List<SmsConversation>,
    search: suspend (String) -> List<SmsConversation>,
): List<SmsConversation>? {
    var query by remember { mutableStateOf("") }
    val term = query.trim()
    var matches by remember(term, conversations) { mutableStateOf<List<SmsConversation>?>(null) }
    var failed by remember(term, conversations) { mutableStateOf(false) }
    OutlinedTextField(
        value = query,
        onValueChange = { query = it },
        label = { Text("Search SMS history") },
        singleLine = true,
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false),
    )
    LaunchedEffect(term, conversations) {
        if (term.isNotEmpty()) {
            delay(SMS_SEARCH_DEBOUNCE_MILLIS)
            try {
                matches = search(term)
            } catch (_: PairingStorageException) {
                failed = true
            }
        }
    }
    if (term.isEmpty()) return conversations
    if (matches == null) Text(if (failed) "SMS search is unavailable." else "Searching SMS history…")
    return matches
}

@Composable
internal fun <T : Any> HistoryFilter(
    label: String,
    options: List<T?>,
    selected: T?,
    describe: (T) -> String,
    onSelected: (T?) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Button(onClick = { expanded = true }, enabled = options.any { it != null }) {
            Text("$label: ${selected?.let(describe) ?: "All"}")
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            for (option in options) {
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

private fun SmsHistoryRetention.label(): String =
    when (this) {
        SmsHistoryRetention.SevenDays -> "7 days"
        SmsHistoryRetention.ThirtyDays -> "30 days"
        SmsHistoryRetention.NinetyDays -> "90 days"
        SmsHistoryRetention.OneYear -> "1 year"
        SmsHistoryRetention.Forever -> "Forever"
    }

private const val FILTER_ID_SUFFIX = 8
private const val SMS_SEARCH_DEBOUNCE_MILLIS = 250L

private fun simLabel(sim: SmsSim): String = "SIM slot ${sim.slot + 1} · ${sim.activationId.takeLast(FILTER_ID_SUFFIX)}"
