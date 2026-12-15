package io.github.yildizib.mirrorline.sms.domain

import kotlin.time.Instant

data class SmsHistoryEntry(
    val sourceId: String,
    val messageId: String,
    val event: SmsEvent,
    val isRead: Boolean = false,
) {
    val isUnread: Boolean get() = !isRead && event.direction == SmsDirection.Incoming
}

data class SmsConversation(
    val sourceId: String,
    val sim: SmsSim,
    val peerAddress: String?,
    val latestAt: Instant,
    val messageCount: Int,
    val unreadMessageIds: Set<String> = emptySet(),
    val preview: String? = null,
    val latestIncomingMessageId: String? = null,
)

fun smsConversations(
    history: List<SmsHistoryEntry>,
    query: String = "",
    matchingContactAddresses: Set<String> = emptySet(),
    privacy: SmsPrivacy = SmsPrivacy.Default,
): List<SmsConversation> {
    if (privacy == SmsPrivacy.NewSmsOnly) return emptyList()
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
                    .filter { it.isUnread }
                    .mapTo(mutableSetOf()) { it.messageId },
                preview = latest.event.body.takeIf { privacy == SmsPrivacy.SenderAndContent },
                latestIncomingMessageId =
                    messages
                        .filter { it.event.direction == SmsDirection.Incoming }
                        .maxByOrNull { it.event.occurredAt }
                        ?.messageId,
            )
        }.sortedByDescending { it.latestAt }
}

private fun SmsEvent.matchesSearch(term: String): Boolean =
    peerAddress?.contains(term, ignoreCase = true) == true || body.contains(term, ignoreCase = true)
