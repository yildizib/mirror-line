package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.NotificationPreferences
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import io.github.yildizib.mirrorline.notifications.domain.NotificationRetention
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days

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

    @Test
    fun recipientDismissalAndRetentionDoNotChangeSourceLifecycleOrRevealOtherScopes() {
        val file = "notification-history-fixture-${notificationTestId()}.db"
        val protection = AndroidKeystoreBox(file)
        val device = DeliveryDevice(notificationTestId(), notificationTestId(), 1, notificationTestId())
        val scope = NotificationHistoryScope(device, notificationTestId(), posted.notification.sourceId)
        val removed = posted.copy(revision = 1, content = null)
        val aged =
            posted.copy(
                notification = posted.notification.copy(instance = notificationTestId()),
                observedAt = posted.observedAt - 2.days,
            )
        try {
            AndroidNotificationHistory(context, file, protection).use { store ->
                assertTrue(store.commit(scope.storageKey, notificationTestId(), "aged", aged))
                assertTrue(store.commit(scope.storageKey, notificationTestId(), "posted", posted))
                assertTrue(store.history(listOf(scope.copy(challengeId = notificationTestId()))).items.isEmpty())
                assertEquals(2, store.history(listOf(scope)).items.size)
                assertFalse(store.dismiss(scope.storageKey, posted.notification, 1))
                assertTrue(store.dismiss(scope.storageKey, posted.notification, 0))
                val dismissed = store.history(listOf(scope)).items.single { it.event == posted }
                assertTrue(dismissed.active)
                assertTrue(dismissed.dismissed)
                assertTrue(store.commit(scope.storageKey, notificationTestId(), "removed", removed))
                store.setPreferences(NotificationPreferences(retention = NotificationRetention.OneDay))
            }
            AndroidNotificationHistory(context, file, protection).use { store ->
                val page = store.history(listOf(scope))
                assertEquals(NotificationRetention.OneDay, page.preferences.retention)
                val retained = page.items.single()
                assertFalse(retained.active)
                assertTrue(retained.dismissed)
                assertEquals(posted.content, retained.content)
            }
        } finally {
            context.deleteDatabase(file)
            context.deleteSharedPreferences("$file.settings")
            protection.clear()
        }
    }

    @Test
    fun undecodableNotificationRowFailsAsStorageFailureAndIsKept() =
        assertCorruptNotificationFailsAsStorage { _, seal -> seal(UNDECODABLE_HISTORY_PLAINTEXT.encodeToByteArray()) }

    @Test
    fun tamperedNotificationCiphertextFailsAsStorageFailureAndIsKept() =
        assertCorruptNotificationFailsAsStorage { stored, _ -> tamperCiphertext(stored) }

    @Test
    fun malformedNotificationEncodingFailsAsStorageFailureAndIsKept() =
        assertCorruptNotificationFailsAsStorage { _, _ -> "not base64 at all!" }

    @Test
    fun corruptNotificationRowBlocksLaterApplyAndDismissWithoutReplacingIt() {
        val file = "notification-history-fixture-${notificationTestId()}.db"
        val protection = AndroidKeystoreBox(file)
        val scope = notificationTestId()
        val corrupt = posted.copy(notification = posted.notification.copy(instance = notificationTestId()))
        try {
            AndroidNotificationHistory(context, file, protection).use { store ->
                assertTrue(store.commit(scope, notificationTestId(), "corrupt", corrupt))
                store.corruptLatestRow(scope, protection) { _, seal ->
                    seal(UNDECODABLE_HISTORY_PLAINTEXT.encodeToByteArray())
                }
                val later = corrupt.copy(revision = 1)
                val failure = runCatching { store.commit(scope, notificationTestId(), "later", later) }
                assertStorageFailure(failure.exceptionOrNull())
                assertStorageFailure(runCatching { store.dismiss(scope, corrupt.notification, 0) }.exceptionOrNull())
                assertEquals(1, store.eventCount(scope))
            }
        } finally {
            context.deleteDatabase(file)
            protection.clear()
        }
    }

    private fun assertCorruptNotificationFailsAsStorage(replacement: HistoryRowReplacement) {
        val file = "notification-history-fixture-${notificationTestId()}.db"
        val protection = AndroidKeystoreBox(file)
        val device = DeliveryDevice(notificationTestId(), notificationTestId(), 1, notificationTestId())
        val scope = NotificationHistoryScope(device, notificationTestId(), posted.notification.sourceId)
        val corrupt = posted.copy(notification = posted.notification.copy(instance = notificationTestId()))
        try {
            AndroidNotificationHistory(context, file, protection).use { store ->
                assertTrue(store.commit(scope.storageKey, notificationTestId(), "valid", posted))
                assertTrue(store.commit(scope.storageKey, notificationTestId(), "corrupt", corrupt))
                store.corruptLatestRow(scope.storageKey, protection, replacement)
                val failure =
                    runBlocking { runCatching { deliveryWith(store).notificationHistory(listOf(scope)) } }
                assertStorageFailure(failure.exceptionOrNull())
                assertEquals(2, store.eventCount(scope.storageKey))
            }
        } finally {
            context.deleteDatabase(file)
            context.deleteSharedPreferences("$file.settings")
            protection.clear()
        }
    }

    private fun deliveryWith(store: AndroidNotificationHistory): AndroidDeliveryEvents {
        val keys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(keys)
        val queue = LocalDeliveryQueue()
        return AndroidDeliveryEvents(
            crypto,
            keys,
            AndroidRecipientKeys(context, keys, crypto),
            AndroidDeliveryStore(context),
            AndroidSmsInbox(context),
            queue,
            AndroidSmsUpload(context, AndroidSmsOutbox(context), crypto, keys, queue),
            notificationHistory = store,
        )
    }

    private fun AndroidNotificationHistory.corruptLatestRow(
        scope: String,
        protection: AndroidKeystoreBox,
        replacement: HistoryRowReplacement,
    ) {
        val latest =
            readableDatabase
                .rawQuery(
                    """
                    SELECT instance, revision, payload FROM notification_event
                    WHERE scope = ? ORDER BY rowid DESC LIMIT 1
                    """.trimIndent(),
                    arrayOf(scope),
                ).use {
                    it.moveToFirst()
                    Triple(it.getString(0), it.getLong(1), it.getString(2))
                }
        val (instance, revision, stored) = latest
        val aad = JSONArray(listOf("mirrorline/notification/1", scope, instance, revision)).toString()
        val seal: (ByteArray) -> String = { plaintext -> protection.encrypt(plaintext, aad.encodeToByteArray()) }
        writableDatabase.execSQL(
            "UPDATE notification_event SET payload = ? WHERE scope = ? AND instance = ? AND revision = ?",
            arrayOf<Any>(replacement(stored, seal), scope, instance, revision),
        )
    }

    private fun AndroidNotificationHistory.eventCount(scope: String): Int =
        readableDatabase.rawQuery("SELECT COUNT(*) FROM notification_event WHERE scope = ?", arrayOf(scope)).use {
            it.moveToFirst()
            it.getInt(0)
        }
}

private fun notificationTestId(): String = UUID.randomUUID().toString()

private fun AndroidNotificationHistory.commit(
    scope: String,
    receipt: String,
    fingerprint: String,
    event: MirroredNotification,
): Boolean = applyEvent(scope, receipt, fingerprint, event) != NotificationCommit.Conflict
