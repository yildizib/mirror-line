package io.github.yildizib.mirrorline.sms.domain

import kotlin.time.Instant

data class SmsHistoryEntry(
    val sourceId: String,
    val messageId: String,
    val event: SmsEvent,
)

data class SmsConversation(
    val sourceId: String,
    val sim: SmsSim,
    val peerAddress: String?,
    val latestAt: Instant,
    val messageCount: Int,
)

fun smsConversations(history: List<SmsHistoryEntry>): List<SmsConversation> =
    history
        .groupBy { entry ->
            val event = entry.event
            val key = SmsConversationKey(entry.sourceId, event.sim, event.peerAddress.orEmpty())
            key to entry.messageId.takeIf { event.peerAddress == null }
        }.values
        .map { messages ->
            val latest = messages.maxBy { it.event.occurredAt }
            SmsConversation(
                latest.sourceId,
                latest.event.sim,
                latest.event.peerAddress,
                latest.event.occurredAt,
                messages.size,
            )
        }.sortedByDescending { it.latestAt }
