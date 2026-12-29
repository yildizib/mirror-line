package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.runtime.mutableStateMapOf
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

internal data class NotificationReplyKey(
    val target: NotificationId,
    val revision: Long,
)

/**
 * Keeps notification reply attempts outside the screen, so pausing, refreshing or leaving the history does
 * not forget a reply whose result is pending or unknown. An unknown result is retried with the same
 * identifier and text, so the Source answers from its journal instead of dispatching a second reply.
 * State is in memory only; the text is kept while the attempt is in flight, unknown or was offline.
 */
@OptIn(ExperimentalUuidApi::class)
internal class NotificationReplyAttempts : ViewModel() {
    private class Attempt(
        val identifier: String,
        val text: String?,
        val outcome: NotificationReplyResult?,
    )

    private val attempts = mutableStateMapOf<NotificationReplyKey, Attempt>()

    fun inFlight(key: NotificationReplyKey): Boolean = attempts[key]?.let { it.outcome == null } == true

    fun outcome(key: NotificationReplyKey): NotificationReplyResult? = attempts[key]?.outcome

    fun pendingText(key: NotificationReplyKey): String? = attempts[key]?.text

    fun send(
        key: NotificationReplyKey,
        text: String,
        transmit: suspend (identifier: String) -> NotificationReplyResult,
    ) {
        val current = attempts[key]
        if (current != null && (current.outcome == null || current.outcome == NotificationReplyResult.Uncertain)) return
        start(key, Uuid.random().toString(), text) { transmit(it) }
    }

    fun retry(
        key: NotificationReplyKey,
        transmit: suspend (identifier: String, text: String) -> NotificationReplyResult,
    ) {
        val current = attempts[key] ?: return
        val text = current.text
        if (current.outcome != NotificationReplyResult.Uncertain || text == null) return
        start(key, current.identifier, text) { transmit(it, text) }
    }

    private fun start(
        key: NotificationReplyKey,
        identifier: String,
        text: String,
        transmit: suspend (String) -> NotificationReplyResult,
    ) {
        val previous = attempts[key]?.outcome
        attempts[key] = Attempt(identifier, text, null)
        viewModelScope.launch {
            val result =
                try {
                    transmit(identifier)
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    NotificationReplyResult.Uncertain
                }
            attempts[key] = settle(identifier, text, previous, result)
        }
    }

    /**
     * Once an identifier has been unknown, only a Dispatched answer resolves it. Offline and Rejected can come
     * from the Primary itself (locked phone, no link) without the Source having seen this identifier, and the
     * first attempt may already have been delivered, so they leave it unknown. On a first attempt Offline is
     * definite: the text is handed back for editing or resending, while Dispatched and Rejected drop it.
     */
    private fun settle(
        identifier: String,
        text: String,
        previous: NotificationReplyResult?,
        result: NotificationReplyResult,
    ): Attempt {
        val unknown =
            result == NotificationReplyResult.Uncertain ||
                (previous == NotificationReplyResult.Uncertain && result != NotificationReplyResult.Dispatched)
        val outcome = if (unknown) NotificationReplyResult.Uncertain else result
        val keep = outcome == NotificationReplyResult.Uncertain || outcome == NotificationReplyResult.Offline
        return Attempt(identifier, text.takeIf { keep }, outcome)
    }
}
