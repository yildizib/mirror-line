@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.NotificationPreferences
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryDeliveryVerification
import io.github.yildizib.mirrorline.client.pairing.application.matchesLocal
import io.github.yildizib.mirrorline.notifications.domain.NotificationHistoryItem
import io.github.yildizib.mirrorline.notifications.domain.NotificationPrivacy
import io.github.yildizib.mirrorline.notifications.domain.NotificationReply
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import io.github.yildizib.mirrorline.notifications.domain.NotificationRetention
import io.github.yildizib.mirrorline.notifications.domain.threadsFor
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

@Composable
internal fun PrimaryNotificationHistory(
    connections: PairingConnections,
    accessToken: () -> String?,
    onBack: () -> Unit,
) {
    val token = accessToken()
    val session = remember(connections, token) { NotificationHistorySession(connections, accessToken) }
    val coroutine = rememberCoroutineScope()
    val attempts = viewModel(key = "notification-reply-attempts") { NotificationReplyAttempts() }
    var foreground by remember { mutableStateOf(false) }
    var refresh by remember { mutableIntStateOf(0) }
    var page by remember(session) { mutableStateOf<NotificationHistoryPage?>(null) }
    var loading by remember { mutableStateOf(true) }
    val change = remember(session) { NotificationHistoryChange(coroutine) { refresh++ } }
    var query by remember(session) { mutableStateOf("") }
    LifecycleResumeEffect(connections) {
        foreground = true
        onPauseOrDispose {
            foreground = false
            page = null
            query = ""
        }
    }
    LaunchedEffect(session, refresh, foreground) {
        if (!foreground) return@LaunchedEffect
        loading = true
        page = null
        page = session.read()
        loading = false
    }
    Text("Mirrored notifications")
    if (foreground) connections.mirroredNotificationAccess?.invoke()
    NotificationHistoryBody(page, query, { query = it }, loading, session, change, attempts)
    if (change.failed) Text("Could not change mirrored notifications.")
    TextButton(onClick = { refresh++ }, enabled = !loading && !change.busy) { Text("Refresh notification history") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
private fun NotificationHistoryBody(
    page: NotificationHistoryPage?,
    query: String,
    onQueryChange: (String) -> Unit,
    loading: Boolean,
    session: NotificationHistorySession,
    change: NotificationHistoryChange,
    attempts: NotificationReplyAttempts,
) {
    if (page == null) {
        Text(if (loading) "Checking notification access…" else "Notification history is unavailable.")
        return
    }
    NotificationHistoryPreferences(page.preferences, enabled = !change.busy) { next ->
        change.run { session.save(next) }
    }
    OutlinedTextField(value = query, onValueChange = onQueryChange, label = { Text("Search notifications") })
    NotificationHistoryResults(
        page,
        query,
        enabled = !change.busy,
        dismiss = { item -> change.run { session.dismiss(item) } },
        attempts = attempts,
        reply = session::reply,
    )
}

private class NotificationHistoryChange(
    private val coroutine: CoroutineScope,
    private val refresh: () -> Unit,
) {
    var busy by mutableStateOf(false)
        private set
    var failed by mutableStateOf(false)
        private set

    fun run(operation: suspend () -> Boolean) {
        busy = true
        coroutine.launch {
            try {
                failed = !operation()
                if (!failed) refresh()
            } finally {
                busy = false
            }
        }
    }
}

@Composable
private fun NotificationHistoryPreferences(
    preferences: NotificationPreferences,
    enabled: Boolean,
    save: (NotificationPreferences) -> Unit,
) {
    Text("Alert preview: ${preferences.privacy.label}")
    for (privacy in NotificationPrivacy.entries) {
        TextButton(
            onClick = { save(preferences.copy(privacy = privacy)) },
            enabled = enabled && privacy != preferences.privacy,
        ) {
            Text(privacy.label)
        }
    }
    Text("Notification retention: ${preferences.retention.label}")
    for (retention in NotificationRetention.entries) {
        TextButton(
            onClick = { save(preferences.copy(retention = retention)) },
            enabled = enabled && retention != preferences.retention,
        ) {
            Text("Keep for ${retention.label}")
        }
    }
}

@Composable
private fun NotificationHistoryResults(
    page: NotificationHistoryPage,
    query: String,
    enabled: Boolean,
    dismiss: (NotificationHistoryItem) -> Unit,
    attempts: NotificationReplyAttempts,
    reply: suspend (NotificationHistoryItem, String, String) -> NotificationReplyResult,
) {
    val threads = remember(page.items, query) { page.items.threadsFor(query) }
    if (threads.isEmpty()) Text("No matching mirrored notifications.")
    for ((thread, items) in threads) {
        Text("${items.first().content.appLabel} · Source ${thread.sourceId.takeLast(SOURCE_LABEL_LENGTH)}")
        thread.conversation?.let { Text(it) }
        for (item in items) {
            NotificationHistoryEntry(item, enabled, dismiss)
            if (item.active && item.content.canReply) {
                NotificationReplyControls(item, attempts, reply)
            }
        }
    }
}

@Composable
private fun NotificationReplyControls(
    item: NotificationHistoryItem,
    attempts: NotificationReplyAttempts,
    send: suspend (NotificationHistoryItem, String, String) -> NotificationReplyResult,
) {
    val key = NotificationReplyKey(item.event.notification, item.event.revision)
    var expanded by remember(item.event) { mutableStateOf(false) }
    var text by remember(item.event) { mutableStateOf(attempts.pendingText(key).orEmpty()) }
    val outcome = attempts.outcome(key)
    LaunchedEffect(outcome) {
        // An offline attempt hands the typed text back; a delivered or refused reply no longer needs it.
        if (outcome == NotificationReplyResult.Dispatched || outcome == NotificationReplyResult.Rejected) text = ""
    }
    val sending = attempts.inFlight(key)
    if (outcome == NotificationReplyResult.Uncertain) {
        TextButton(onClick = { attempts.retry(key) { id, same -> send(item, same, id) } }) {
            Text("Check notification reply again")
        }
    } else if (expanded) {
        OutlinedTextField(
            value = text,
            onValueChange = { text = it.take(NotificationReply.MAX_REPLY_LENGTH) },
            enabled = !sending,
            label = { Text("Notification reply") },
        )
        TextButton(onClick = {
            attempts.send(key, text) { id -> send(item, text, id) }
            expanded = false
        }, enabled = !sending && text.isNotBlank()) { Text("Send notification reply") }
    } else {
        TextButton(onClick = { expanded = true }, enabled = !sending) { Text("Reply to notification") }
    }
    if (sending) Text("Sending reply…") else outcome?.let { Text(it.replyStatus) }
}

private val NotificationReplyResult.replyStatus: String
    get() =
        when (this) {
            NotificationReplyResult.Dispatched -> "Reply handed to the Source app."
            NotificationReplyResult.Rejected -> "Reply was not sent. The notification or permission may have changed."
            NotificationReplyResult.Offline -> "Reply was not sent. Source is offline."
            NotificationReplyResult.Uncertain -> "Reply status is unknown. Check the Source app before sending again."
        }

@Composable
private fun NotificationHistoryEntry(
    item: NotificationHistoryItem,
    enabled: Boolean,
    dismiss: (NotificationHistoryItem) -> Unit,
) {
    item.content.title?.let { Text(it) }
    for (message in item.content.messages) {
        Text(listOfNotNull(message.sender, message.body).joinToString(": "))
    }
    when {
        !item.active -> {
            Text("Removed on Source")
        }

        item.dismissed -> {
            Text("Alert dismissed")
        }

        else -> {
            TextButton(onClick = { dismiss(item) }, enabled = enabled) { Text("Dismiss alert") }
        }
    }
}

private class NotificationHistorySession(
    private val connections: PairingConnections,
    private val accessToken: () -> String?,
) {
    suspend fun read(): NotificationHistoryPage? =
        try {
            val authorized = scopes()
            authorized?.let { connections.deliveryEvents.notificationHistory(it) }
        } catch (_: PairingStorageException) {
            null
        }

    suspend fun save(preferences: NotificationPreferences): Boolean =
        try {
            connections.deliveryEvents.setNotificationPreferences(preferences)
            true
        } catch (_: PairingStorageException) {
            false
        }

    suspend fun dismiss(item: NotificationHistoryItem): Boolean =
        try {
            val id = item.event.notification
            val scope = scopes()?.singleOrNull { it.sourceId == id.sourceId }
            scope?.let { connections.deliveryEvents.dismissNotification(it, id, item.event.revision) } == true
        } catch (_: PairingStorageException) {
            false
        }

    suspend fun reply(
        item: NotificationHistoryItem,
        text: String,
        identifier: String,
    ): NotificationReplyResult {
        val token = accessToken()
        val id = item.event.notification
        val send = connections.notificationReply
        val scope = scopes()?.singleOrNull { it.sourceId == id.sourceId }
        val eligible = item.active && item.content.canReply
        val authorized = token != null && scope != null && send != null
        if (!authorized || !eligible) return NotificationReplyResult.Rejected
        return try {
            val primary = PrimaryDeliveryVerification(connections.gateway, connections.keys, connections.deliveryKeys)
            val link = primary.actionLink(token, scope.challengeId, SharingPermission.ReplyToNotifications)
            val command = NotificationReply(id, item.event.revision, text)
            if (link == null || link.delivery.peer.device.deviceId != id.sourceId) {
                NotificationReplyResult.Rejected
            } else {
                send(link, command, identifier)
            }
        } catch (_: PairingStorageException) {
            NotificationReplyResult.Uncertain
        }
    }

    private suspend fun scopes(): List<NotificationHistoryScope>? {
        val token = accessToken() ?: return null
        val listed = connections.links.list(token) as? PairingResult.Success
        return listed?.value?.filter { it.status == LinkStatus.Active }?.let { links ->
            if (links.isEmpty()) return@let emptyList()
            val local = (connections.deliveryKeys.register(token, null) as? PairingResult.Success)?.value
            val primary = PrimaryDeliveryVerification(connections.gateway, connections.keys, connections.deliveryKeys)
            local?.let { device ->
                links.mapNotNull { link ->
                    val proof = primary.proof(token, link.challengeId) ?: return@mapNotNull null
                    NotificationHistoryScope(device, link.challengeId, link.sourceDeviceId).takeIf {
                        matchesLocal(device, proof) && proof.peerId == link.sourceDeviceId &&
                            SharingPermission.ViewNotifications in proof.consent.permissions
                    }
                }
            }
        }
    }
}

private val NotificationPrivacy.label: String
    get() =
        when (this) {
            NotificationPrivacy.NewNotificationOnly -> "Generic notification"
            NotificationPrivacy.AppAndSender -> "App and sender"
            NotificationPrivacy.AppSenderAndContent -> "App, sender and content"
        }

private val NotificationRetention.label: String
    get() =
        when (this) {
            NotificationRetention.OneDay -> "1 day"
            NotificationRetention.SevenDays -> "7 days"
            NotificationRetention.ThirtyDays -> "30 days"
        }

private const val SOURCE_LABEL_LENGTH = 8
