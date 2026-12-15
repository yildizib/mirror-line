package io.github.yildizib.mirrorline.notifications.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Instant

class NotificationReplyTest {
    private val source = "2f6c2c17-0c20-4a48-9049-fa052b53f146"
    private val primary = "b290221b-992e-4164-b00b-7e0c6c8c5210"
    private val instance = "973ae07d-6512-4d68-9f6f-00525b20e3fe"
    private val target = NotificationId(source, NotificationApp("example.messages"), instance)
    private val instant = Instant.parse("2026-12-16T00:00:00Z")
    private val reply = NotificationReply(target, 3, "Synthetic reply")

    @Test
    fun requiresTheExactActiveAppInstanceAndRevision() {
        val content = NotificationContent("Fixture", null, null, emptyList(), canReply = true)
        val event = MirroredNotification(target, 3, instant, content)
        assertTrue(reply.targets(event))
        assertFalse(reply.targets(event.copy(revision = 4)))
        assertFalse(reply.targets(event.copy(content = null)))
        assertFalse(reply.targets(event.copy(content = content.copy(canReply = false))))
        assertFalse(reply.targets(event.copy(notification = target.copy(app = NotificationApp("example.other")))))
        assertFalse(reply.targets(event.copy(notification = target.copy(instance = primary))))
    }

    @Test
    fun requiresReplyPurposePermissionSourceAndWireVersion() {
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                instance,
                primary,
                source,
                1,
                "a".repeat(64),
                instant,
                DeliveryPurpose.Action,
                SharingPermission.ReplyToNotifications,
            )
        assertTrue(reply.matches(header))
        assertFalse(reply.matches(header.copy(purpose = DeliveryPurpose.Event)))
        assertFalse(reply.matches(header.copy(permission = SharingPermission.ViewNotifications)))
        assertFalse(reply.matches(header.copy(recipientId = primary)))
        assertFalse(reply.copy(version = 2).matches(header))
    }
}
