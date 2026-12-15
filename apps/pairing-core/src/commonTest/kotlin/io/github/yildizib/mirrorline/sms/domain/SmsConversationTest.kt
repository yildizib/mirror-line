package io.github.yildizib.mirrorline.sms.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.time.Instant

class SmsConversationTest {
    @Test
    fun matchesSenderAndOlderMessageWithoutShrinkingTheConversation() {
        val sim = SmsSim(0, "00000000-0000-0000-0000-000000000001")
        val older =
            SmsEvent(
                SmsEvent.VERSION,
                sim,
                "+12025550123",
                SmsDirection.Incoming,
                Instant.fromEpochSeconds(5),
                "Earlier body",
            )
        val newer = older.copy(occurredAt = Instant.fromEpochSeconds(6), body = "Newer")
        val history = listOf(SmsHistoryEntry("source", "1", older), SmsHistoryEntry("source", "2", newer))
        val full = smsConversations(history)
        assertNull(full.single().preview)
        val visible = smsConversations(history, privacy = SmsPrivacy.SenderAndContent).single()
        assertEquals(newer.body, visible.preview)
        assertEquals(emptyList(), smsConversations(history, privacy = SmsPrivacy.NewSmsOnly))
        assertEquals(full, smsConversations(history, "contact name", setOf("+12025550123")))
        assertEquals(emptyList(), smsConversations(history, "contact name", setOf("+12025550000")))
        assertEquals(full, smsConversations(history, "  eARLIER Body "))
        assertEquals(full, smsConversations(history, "5550123"))
        assertEquals(full, smsConversations(history, "  "))
        assertEquals(emptyList(), smsConversations(history, "wrong term"))
        val hidden = SmsHistoryEntry("source", "3", older.copy(peerAddress = null, body = "Hidden sender match"))
        assertEquals(listOf(null), smsConversations(history + hidden, "hidden sender").map { it.peerAddress })
        val partiallyRead = listOf(history.first().copy(isRead = true), history.last())
        assertEquals(setOf("2"), smsConversations(partiallyRead, "earlier body").single().unreadMessageIds)
    }

    @Test
    fun groupsBothDirectionsWithoutMergingSourcesSimActivationsOrUnknownSenders() {
        val original = SmsSim(0, "00000000-0000-0000-0000-000000000001")
        val replacement = SmsSim(0, "00000000-0000-0000-0000-000000000002")
        val earlier = Instant.fromEpochSeconds(10)
        val later = Instant.fromEpochSeconds(20)
        val incoming = SmsEvent(SmsEvent.VERSION, original, "+12025550123", SmsDirection.Incoming, earlier, "in")
        val reply = incoming.copy(direction = SmsDirection.Outgoing, occurredAt = later, body = "out")
        val conversations =
            smsConversations(
                listOf(
                    SmsHistoryEntry("source-a", "1", incoming),
                    SmsHistoryEntry("source-a", "2", reply),
                    SmsHistoryEntry("source-b", "3", incoming),
                    SmsHistoryEntry("source-a", "4", incoming.copy(sim = replacement)),
                    SmsHistoryEntry("source-a", "5", incoming.copy(peerAddress = null)),
                    SmsHistoryEntry("source-a", "6", incoming.copy(peerAddress = null)),
                ),
            )
        assertEquals(5, conversations.size)
        assertEquals(2, conversations.count { it.peerAddress == null })
        val newest =
            SmsConversation(
                "source-a",
                original,
                incoming.peerAddress,
                later,
                2,
                setOf("1"),
                latestIncomingMessageId = "1",
            )
        assertEquals(newest, conversations.first())
    }
}
