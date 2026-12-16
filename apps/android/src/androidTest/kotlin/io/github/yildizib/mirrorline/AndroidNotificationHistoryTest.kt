package io.github.yildizib.mirrorline

import android.database.sqlite.SQLiteDatabase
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
    fun corruptHistoryRowDuringSwipeDismissalIsContainedByNotificationProtection() {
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
                // The dismiss receiver runs exactly this call on its background executor.
                protectNotification { store.dismiss(scope, corrupt.notification, 0) }
                assertFalse(store.dismissed(scope, corrupt.notification))
            }
        } finally {
            context.deleteDatabase(file)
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
                val events = store.readableDatabase.rowSnapshot("notification_event")
                val receipts = store.readableDatabase.rowSnapshot("notification_receipt")
                val later = corrupt.copy(revision = 1)
                val failure = runCatching { store.commit(scope, notificationTestId(), "later", later) }
                assertStorageFailure(failure.exceptionOrNull())
                assertStorageFailure(runCatching { store.dismiss(scope, corrupt.notification, 0) }.exceptionOrNull())
                assertEquals(events, store.readableDatabase.rowSnapshot("notification_event"))
                assertEquals(receipts, store.readableDatabase.rowSnapshot("notification_receipt"))
            }
        } finally {
            context.deleteDatabase(file)
            protection.clear()
        }
    }

    @Test
    fun undecodableVersionOneRowFailsUpgradeAndLeavesVersionSchemaAndRowsUnchanged() {
        val file = "notification-history-v1-${notificationTestId()}.db"
        val protection = AndroidKeystoreBox(file)
        val scope = notificationTestId()
        val instance = notificationTestId()
        val path = context.getDatabasePath(file).path
        val seeded: List<List<String?>>
        try {
            SQLiteDatabase.openOrCreateDatabase(path, null).use { db ->
                db.execSQL(
                    "CREATE TABLE notification_event (scope TEXT NOT NULL, instance TEXT NOT NULL, " +
                        "revision INTEGER NOT NULL, payload TEXT NOT NULL, PRIMARY KEY (scope, instance, revision))",
                )
                db.execSQL(
                    "CREATE TABLE notification_receipt " +
                        "(scope TEXT, id TEXT, fingerprint TEXT, PRIMARY KEY (scope, id))",
                )
                val aad = JSONArray(listOf("mirrorline/notification/1", scope, instance, 0)).toString()
                val plaintext = UNDECODABLE_HISTORY_PLAINTEXT.encodeToByteArray()
                val payload = protection.encrypt(plaintext, aad.encodeToByteArray())
                db.execSQL("INSERT INTO notification_event VALUES (?, ?, 0, ?)", arrayOf(scope, instance, payload))
                db.version = 1
                seeded = listOf(listOf(scope, instance, "0", payload))
            }
            val failure =
                runCatching { AndroidNotificationHistory(context, file, protection).use { it.readableDatabase } }
            assertStorageFailure(failure.exceptionOrNull())
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                assertEquals(1, db.version)
                assertEquals(listOf("scope", "instance", "revision", "payload"), db.columnNames("notification_event"))
                assertEquals(seeded, db.rowSnapshot("notification_event"))
                assertEquals(emptyList<List<String?>>(), db.rowSnapshot("notification_receipt"))
            }
        } finally {
            context.deleteDatabase(file)
            protection.clear()
        }
    }

    private fun SQLiteDatabase.columnNames(table: String): List<String> =
        rawQuery("PRAGMA table_info($table)", null).use { rows ->
            buildList {
                while (rows.moveToNext()) add(rows.getString(1))
            }
        }

    @Test
    fun nullNotificationReceiptFingerprintFailsApplyWithoutChangingRows() {
        val file = "notification-history-fixture-${notificationTestId()}.db"
        val protection = AndroidKeystoreBox(file)
        val scope = notificationTestId()
        val receipt = notificationTestId()
        try {
            AndroidNotificationHistory(context, file, protection).use { store ->
                assertTrue(store.commit(scope, receipt, "posted", posted))
                store.writableDatabase.execSQL(
                    "UPDATE notification_receipt SET fingerprint = NULL WHERE scope = ? AND id = ?",
                    arrayOf(scope, receipt),
                )
                val events = store.readableDatabase.rowSnapshot("notification_event")
                val receipts = store.readableDatabase.rowSnapshot("notification_receipt")
                assertStorageFailure(runCatching { store.commit(scope, receipt, "posted", posted) }.exceptionOrNull())
                assertEquals(events, store.readableDatabase.rowSnapshot("notification_event"))
                assertEquals(receipts, store.readableDatabase.rowSnapshot("notification_receipt"))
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
                val events = store.readableDatabase.rowSnapshot("notification_event")
                val failure =
                    runBlocking { runCatching { deliveryWith(store).notificationHistory(listOf(scope)) } }
                assertStorageFailure(failure.exceptionOrNull())
                assertEquals(events, store.readableDatabase.rowSnapshot("notification_event"))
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
    ): String {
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
        val payload = replacement(stored, seal)
        writableDatabase.execSQL(
            "UPDATE notification_event SET payload = ? WHERE scope = ? AND instance = ? AND revision = ?",
            arrayOf<Any>(payload, scope, instance, revision),
        )
        return payload
    }
}

private fun notificationTestId(): String = UUID.randomUUID().toString()

private fun AndroidNotificationHistory.commit(
    scope: String,
    receipt: String,
    fingerprint: String,
    event: MirroredNotification,
): Boolean = applyEvent(scope, receipt, fingerprint, event) != NotificationCommit.Conflict
