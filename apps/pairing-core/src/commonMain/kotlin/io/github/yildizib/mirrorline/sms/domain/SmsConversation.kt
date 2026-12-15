package io.github.yildizib.mirrorline.sms.domain

import kotlin.time.Instant

data class SmsHistoryEntry(
    val sourceId: String,
    val messageId: String,
    val event: SmsEvent,
    val isRead: Boolean = false,
)

data class SmsConversation(
    val sourceId: String,
    val sim: SmsSim,
    val peerAddress: String?,
    val latestAt: Instant,
    val messageCount: Int,
    val unreadMessageIds: Set<String> = emptySet(),
)

fun smsConversations(
    history: List<SmsHistoryEntry>,
    query: String = "",
    matchingContactAddresses: Set<String> = emptySet(),
): List<SmsConversation> {
    val term = query.trim()
    return history
        .groupBy { entry ->
            val event = entry.event
            val key = SmsConversationKey(entry.sourceId, event.sim, event.peerAddress.orEmpty())
            key to entry.messageId.takeIf { event.peerAddress == null }
        }.values
        .filter { messages ->
            val peer = messages.first().event.peerAddress
            term.isEmpty() || peer in matchingContactAddresses || messages.any { it.event.matchesSearch(term) }
        }.map { messages ->
            val latest = messages.maxBy { it.event.occurredAt }
            SmsConversation(
                latest.sourceId,
                latest.event.sim,
                latest.event.peerAddress,
                latest.event.occurredAt,
                messages.size,
                messages
                    .filter { !it.isRead && it.event.direction == SmsDirection.Incoming }
                    .mapTo(mutableSetOf()) { it.messageId },
            )
        }.sortedByDescending { it.latestAt }
}

private fun SmsEvent.matchesSearch(term: String): Boolean =
    peerAddress?.contains(term, ignoreCase = true) == true || body.contains(term, ignoreCase = true)
