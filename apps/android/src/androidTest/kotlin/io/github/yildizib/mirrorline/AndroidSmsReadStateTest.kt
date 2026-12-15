package io.github.yildizib.mirrorline

import android.content.Context
import android.database.DatabaseUtils
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock

class AndroidSmsReadStateTest {
    @Test
    fun migratesAndMarksOnlyTheSelectedReceiptsAcrossReopenAndReplay() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = "mirrorline-read-state-${UUID.randomUUID()}.db"
        val box = AndroidKeystoreBox(database)
        val primary = DeliveryDevice("account", "primary", 1, "key")
        val scope = SmsHistoryScope(primary, "challenge", "source")
        val foreign = scope.copy(local = primary.copy(accountId = "other"))
        val now = Clock.System.now()
        val event = SmsEvent(SmsEvent.VERSION, sim, "+12025550101", SmsDirection.Incoming, now, FIXTURE_BODY)
        val binding = smsReceiptContext(scope.storageKey, LEGACY, FINGERPRINT)
        val encrypted = box.encrypt(SmsEventJson.encode(event), binding)
        try {
            createLegacyHistory(context, database, scope.storageKey, encrypted)
            AndroidSmsInbox(context, box, database).use { inbox ->
                val snapshot = inbox.page(listOf(scope)).conversations.single()
                assertEquals(setOf(LEGACY), snapshot.unreadMessageIds)
                assertTrue(inbox.commit(foreign.storageKey, LEGACY, FINGERPRINT, event))
                assertTrue(inbox.commit(scope.storageKey, LATER, FINGERPRINT, event))
                inbox.markRead(listOf(scope), snapshot)
            }
            AndroidSmsInbox(context, box, database).use { reopened ->
                assertTrue(reopened.commit(scope.storageKey, LEGACY, FINGERPRINT, event))
                val readConversation = reopened.page(listOf(scope), "fixture").conversations.single()
                assertEquals(setOf(LATER), readConversation.unreadMessageIds)
                val foreignConversation = reopened.page(listOf(foreign)).conversations.single()
                assertEquals(setOf(LEGACY), foreignConversation.unreadMessageIds)
                val persisted =
                    DatabaseUtils.stringForQuery(
                        reopened.readableDatabase,
                        "SELECT protected_event FROM sms_receipt WHERE scope = ? AND message_id = ?",
                        arrayOf(scope.storageKey, LEGACY),
                    )
                assertEquals(encrypted, persisted)
            }
        } finally {
            context.deleteDatabase(database)
            box.clear()
        }
    }

    private fun createLegacyHistory(
        context: Context,
        database: String,
        scope: String,
        encrypted: String,
    ) {
        context.openOrCreateDatabase(database, Context.MODE_PRIVATE, null).use { db ->
            db.execSQL(
                """
                CREATE TABLE sms_receipt (
                    scope TEXT NOT NULL, message_id TEXT NOT NULL, fingerprint TEXT NOT NULL,
                    protected_event TEXT NOT NULL,
                    PRIMARY KEY (scope, message_id)
                )
                """.trimIndent(),
            )
            db.execSQL("INSERT INTO sms_receipt VALUES (?, ?, ?, ?)", arrayOf(scope, LEGACY, FINGERPRINT, encrypted))
            db.version = 1
        }
    }
}

private val sim = SmsSim(0, "00000000-0000-0000-0000-000000000001")
private const val LEGACY = "legacy"
private const val LATER = "later"
private const val FINGERPRINT = "verified-fingerprint"
private const val FIXTURE_BODY = "Read-state fixture"
