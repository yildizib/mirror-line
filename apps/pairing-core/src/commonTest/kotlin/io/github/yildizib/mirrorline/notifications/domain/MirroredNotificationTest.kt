package io.github.yildizib.mirrorline.notifications.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.test.Test
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Instant

class MirroredNotificationTest {
    private val now = Instant.parse("2026-12-16T00:00:00Z")
    private val app = NotificationApp("example.messages")
    private val otherApp = NotificationApp("example.other")
    private val identity = NotificationId(id(1), app, id(2))
    private val message = NotificationMessage(id(3), "Fixture sender", "Fixture message")
    private val content = NotificationContent("Messages", "Thread", "A title", listOf(message), canReply = true)
    private val posted = MirroredNotification(identity, 0, now, content)

    @Test
    fun viewAndReplyRequireTheirOwnLinkAndAppGrants() {
        val both = SourceConsent(1, setOf(SharingPermission.ViewNotifications, SharingPermission.ReplyToNotifications))
        val fullAppGrant = mapOf(app to NotificationAppGrant(view = true, reply = true))
        val full = NotificationSharing(both, fullAppGrant)
        assertTrue(full.canView(app))
        assertTrue(full.canReply(app))
        assertFalse(full.canView(otherApp))
        assertFalse(full.canReply(otherApp))

        val viewOnlyApp = full.copy(apps = mapOf(app to NotificationAppGrant(view = true)))
        assertTrue(viewOnlyApp.canView(app))
        assertFalse(viewOnlyApp.canReply(app))

        val viewOnlyLink = full.copy(consent = both.copy(permissions = setOf(SharingPermission.ViewNotifications)))
        assertTrue(viewOnlyLink.canView(app))
        assertFalse(viewOnlyLink.canReply(app))
        assertFalse(full.copy(consent = SourceConsent()).canReply(app))
        assertFalse(full.copy(apps = mapOf(app to NotificationAppGrant())).canReply(app))
        assertFailsWith<IllegalArgumentException> { NotificationAppGrant(reply = true) }
    }

    @Test
    fun removalCannotBeReversedByLateUpdatesOrMergedWithAnotherApp() {
        val update = posted.copy(revision = 1)
        val removed = update.copy(revision = 2, content = null)
        assertTrue(update.advances(posted))
        assertTrue(removed.advances(update))
        assertFalse(update.advances(update))
        assertFalse(update.advances(removed))
        assertFalse(update.copy(revision = 3).advances(removed))
        assertFalse(update.copy(notification = identity.copy(app = otherApp)).advances(posted))
        assertFalse(update.copy(notification = identity.copy(instance = id(4))).advances(posted))
        assertFalse(update.copy(version = 2).advances(posted))
    }

    @Test
    fun onlySignedNotificationEventRouteMatches() {
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                id(4),
                identity.sourceId,
                id(5),
                1,
                "a".repeat(64),
                now,
                DeliveryPurpose.Event,
                SharingPermission.ViewNotifications,
            )
        assertTrue(posted.matches(header))
        assertFalse(posted.matches(header.copy(permission = SharingPermission.ViewCalls)))
        assertFalse(posted.matches(header.copy(senderId = id(6))))
        assertFalse(posted.matches(header.copy(purpose = DeliveryPurpose.Action)))
        assertFalse(posted.copy(version = 2).matches(header))
    }

    @Test
    fun invalidIdentityAndUnboundedOrDuplicateMessageDataAreRejected() {
        assertFailsWith<IllegalArgumentException> { NotificationApp("package/path") }
        assertFailsWith<IllegalArgumentException> { identity.copy(instance = "platform-key") }
        assertFailsWith<IllegalArgumentException> { message.copy(sender = "") }
        assertFailsWith<IllegalArgumentException> { message.copy(body = " ".repeat(5)) }
        assertFailsWith<IllegalArgumentException> { message.copy(body = "X".repeat(2_049)) }
        assertFailsWith<IllegalArgumentException> { content.copy(appLabel = "") }
        assertFailsWith<IllegalArgumentException> { content.copy(conversation = "") }
        assertFailsWith<IllegalArgumentException> { content.copy(title = "") }
        assertFailsWith<IllegalArgumentException> { content.copy(messages = listOf(message, message)) }
        assertFailsWith<IllegalArgumentException> { posted.copy(revision = -1) }
    }
}

private fun id(lastDigit: Int): String = "00000000-0000-4000-8000-00000000000$lastDigit"
