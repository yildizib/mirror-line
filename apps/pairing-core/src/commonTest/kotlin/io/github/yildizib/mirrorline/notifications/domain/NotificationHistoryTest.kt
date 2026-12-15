package io.github.yildizib.mirrorline.notifications.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class NotificationHistoryTest {
    private val now = Instant.parse("2026-12-16T00:00:00Z")
    private val app = NotificationApp("example.messages")
    private val source = "b290221b-992e-4164-b00b-7e0c6c8c5210"
    private val instance = "2f6c2c17-0c20-4a48-9049-fa052b53f146"
    private val content =
        NotificationContent(
            "Fixture App",
            "Announcements",
            "Private title",
            listOf(NotificationMessage(instance, "Alex", "Private message")),
            canReply = false,
        )

    @Test
    fun defaultPreviewShowsOnlyAppAndSender() {
        assertEquals(NotificationPreview("Fixture App", "Alex"), NotificationPrivacy.Default.preview(content))
        assertEquals(NotificationPreview(), NotificationPrivacy.NewNotificationOnly.preview(content))
        assertEquals(
            NotificationPreview("Fixture App", "Alex", "Private message"),
            NotificationPrivacy.AppSenderAndContent.preview(content),
        )
        val noSender = content.copy(messages = emptyList())
        assertEquals(NotificationPreview("Fixture App"), NotificationPrivacy.Default.preview(noSender))
        assertEquals("Private title", NotificationPrivacy.AppSenderAndContent.preview(noSender).message)
    }

    @Test
    fun retentionExpiresAtTheSelectedDevicePolicyBoundary() {
        assertEquals(NotificationRetention.SevenDays, NotificationRetention.Default)
        assertEquals(now - 7.days, NotificationRetention.Default.cutoff(now))
        assertEquals(now - 1.days, NotificationRetention.OneDay.cutoff(now))
        assertEquals(now - 30.days, NotificationRetention.ThirtyDays.cutoff(now))
    }

    @Test
    fun historyFiltersCaseInsensitivelyAndGroupsBySourceAppAndConversation() {
        val id = NotificationId(source, app, instance)
        val event = MirroredNotification(id, 0, now, content)
        val entries =
            listOf(
                NotificationHistoryItem(event, active = true, dismissed = false),
                NotificationHistoryItem(
                    event.copy(content = content.copy(conversation = null), observedAt = now - 1.seconds),
                    active = false,
                    dismissed = true,
                ),
                NotificationHistoryItem(
                    event.copy(notification = id.copy(sourceId = instance)),
                    active = false,
                    dismissed = false,
                ),
                NotificationHistoryItem(
                    event.copy(notification = id.copy(app = NotificationApp("example.other"))),
                    active = true,
                    dismissed = false,
                ),
            )
        assertEquals(4, entries.threadsFor(" ").size)
        assertEquals(4, entries.threadsFor(" aLeX ").size)
        assertEquals(4, entries.threadsFor("private message").size)
        assertEquals(3, entries.threadsFor("Announcements").size)
        assertTrue(entries.threadsFor("unknown").isEmpty())
        assertEquals(entries[1], entries.threadsFor("")[NotificationThread(source, app, null)]?.single())
    }
}
