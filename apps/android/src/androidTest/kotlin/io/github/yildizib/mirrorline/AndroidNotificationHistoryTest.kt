package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock

class AndroidNotificationHistoryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val posted =
        MirroredNotification(
            NotificationId(notificationTestId(), NotificationApp("example.messages"), notificationTestId()),
            0,
            Clock.System.now(),
            NotificationContent(
                "Example",
                null,
                null,
                listOf(NotificationMessage(notificationTestId(), "Fixture Sender", "plaintext detection marker")),
                canReply = true,
            ),
        )

    @Test
    fun textOnlyWireFormatPreservesPostAndRemovalAndRejectsMalformedFields() {
        val removed = posted.copy(revision = 1, content = null)
        assertEquals(posted, NotificationEventJson.decode(NotificationEventJson.encode(posted)))
        assertEquals(removed, NotificationEventJson.decode(NotificationEventJson.encode(removed)))
        val unsupported = JSONObject(NotificationEventJson.encode(posted).decodeToString()).put("version", 2)
        assertNull(NotificationEventJson.decode(unsupported.toString().encodeToByteArray()))
        val invalidType = JSONObject(NotificationEventJson.encode(posted).decodeToString()).put("content", "text")
        assertNull(NotificationEventJson.decode(invalidType.toString().encodeToByteArray()))
    }

    @Test
    fun protectedHistoryAndReceiptsSurviveReopenWithoutRevivingRemovedNotifications() {
        val file = "notification-history-fixture-${notificationTestId()}.db"
        val protection = AndroidKeystoreBox(file)
        val scope = notificationTestId()
        val receipt = notificationTestId()
        val removed = posted.copy(revision = 1, content = null)
        try {
            AndroidNotificationHistory(context, file, protection).use { store ->
                assertTrue(store.commit(scope, receipt, "posted", posted))
                assertTrue(store.commit(scope, notificationTestId(), "removed", removed))
            }
            AndroidNotificationHistory(context, file, protection).use { store ->
                assertTrue(store.commit(scope, receipt, "posted", posted))
                assertFalse(store.commit(scope, receipt, "conflict", posted))
                assertTrue(store.commit(scope, notificationTestId(), "delayed", posted.copy(revision = 2)))
                val query = "SELECT payload, instance FROM notification_event ORDER BY revision"
                store.readableDatabase.rawQuery(query, null).use { rows ->
                    assertEquals(2, rows.count)
                    assertTrue(rows.moveToFirst())
                    assertFalse(rows.getString(0).contains("plaintext detection marker"))
                    assertFalse(rows.getString(0).contains("Fixture Sender"))
                    assertFalse(rows.getString(1).contains(posted.notification.app.id))
                }
            }
        } finally {
            context.deleteDatabase(file)
            protection.clear()
        }
    }
}

private fun notificationTestId(): String = UUID.randomUUID().toString()
