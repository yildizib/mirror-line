package io.github.yildizib.mirrorline.notifications.domain

import kotlin.time.Duration
import kotlin.time.Duration.Companion.days
import kotlin.time.Instant

enum class NotificationRetention(
    private val duration: Duration,
) {
    OneDay(1.days),
    SevenDays(7.days),
    ThirtyDays(30.days),
    ;

    fun cutoff(now: Instant): Instant = now - duration

    companion object {
        val Default = SevenDays
    }
}

data class NotificationHistoryItem(
    val event: MirroredNotification,
    val active: Boolean,
    val dismissed: Boolean,
) {
    val content: NotificationContent get() = checkNotNull(event.content)
}

data class NotificationThread(
    val sourceId: String,
    val app: NotificationApp,
    val conversation: String?,
)

fun List<NotificationHistoryItem>.threadsFor(query: String): Map<NotificationThread, List<NotificationHistoryItem>> {
    val term = query.trim()
    return asSequence()
        .filter { it.content.matchesQuery(term) }
        .sortedByDescending { it.event.observedAt }
        .groupBy { item ->
            val id = item.event.notification
            NotificationThread(id.sourceId, id.app, item.content.conversation)
        }
}

private fun NotificationContent.matchesQuery(term: String): Boolean =
    listOf(appLabel, conversation, title).any { it?.contains(term, ignoreCase = true) == true } ||
        messages.any { message ->
            message.body.contains(term, ignoreCase = true) || message.sender?.contains(term, ignoreCase = true) == true
        }
