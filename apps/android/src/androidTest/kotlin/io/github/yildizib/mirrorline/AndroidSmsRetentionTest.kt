package io.github.yildizib.mirrorline

import android.database.DatabaseUtils
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days
import kotlin.time.Instant

class AndroidSmsRetentionTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val now = Clock.System.now()

    @Test
    fun expiresProtectedHistoryWithoutResurrectingItAndKeepsRecentReceipts() {
        val name = "mirrorline-retention-test-${UUID.randomUUID()}"
        val database = "$name.db"
        val protector = AndroidKeystoreBox(name)
        val scope = SmsHistoryScope(DeliveryDevice("account", "primary", 1, "key"), "challenge", "source")
        val old = sms(EXPIRED_SENDER, now - 30.days, "retention expired phrase")
        val recent = sms(RECENT_SENDER, now - 1.days, "retention recent phrase")
        try {
            AndroidSmsInbox(context, protector, database) { now }.use { inbox ->
                assertEquals(SmsHistoryRetention.NinetyDays, inbox.retention())
                assertTrue(inbox.commit(scope.storageKey, OLD_ID, FINGERPRINT, old))
                assertTrue(inbox.commit(scope.storageKey, RECENT_ID, FINGERPRINT, recent))
                inbox.setRetention(SmsHistoryRetention.ThirtyDays)
            }
            AndroidSmsInbox(context, protector, database) { now }.use { reopened ->
                assertEquals(SmsHistoryRetention.ThirtyDays, reopened.retention())
                assertTrue(reopened.page(listOf(scope), "expired phrase").conversations.isEmpty())
                val recentConversation = reopened.page(listOf(scope)).conversations.single()
                assertEquals(RECENT_SENDER, recentConversation.peerAddress)
                assertEquals(1L, clearedReceipts(reopened))
                reopened.setRetention(SmsHistoryRetention.Forever)
                assertTrue(reopened.commit(scope.storageKey, OLD_ID, FINGERPRINT, old))
                assertFalse(reopened.commit(scope.storageKey, OLD_ID, "conflicting", old))
            }
            AndroidSmsInbox(context, protector, database) { now }.use { reopened ->
                val found = reopened.page(listOf(scope), "recent phrase").conversations
                assertEquals(RECENT_SENDER, found.single().peerAddress)
                assertTrue(reopened.page(listOf(scope), "expired phrase").conversations.isEmpty())
                assertEquals(1L, clearedReceipts(reopened))
            }
        } finally {
            context.deleteDatabase(database)
            context.deleteSharedPreferences("$database-settings")
            protector.clear()
        }
    }

    @Test
    fun preparePairedPrimaryRetentionFixture() {
        val command = InstrumentationRegistry.getArguments().getString("smsRetentionFixture")
        assumeTrue("Requires the isolated paired Primary fixture.", command in listOf("seed", "clean"))
        val old = sms(EXPIRED_SENDER, now - 91.days, "retention expired phrase")
        val recent = sms(RECENT_SENDER, now - 1.days, "retention recent phrase")
        AndroidSmsInbox(context, now = { old.occurredAt }).use { inbox ->
            val db = inbox.writableDatabase
            val fixtureIds = arrayOf(OLD_ID, RECENT_ID, FINGERPRINT)
            db.delete("sms_receipt", "message_id IN (?, ?) AND fingerprint = ?", fixtureIds)
            if (command == "seed") {
                val scope = DatabaseUtils.stringForQuery(db, "SELECT scope FROM sms_receipt LIMIT 1", null)
                assertEquals(SmsHistoryRetention.NinetyDays, inbox.retention())
                assertTrue(inbox.commit(scope, OLD_ID, FINGERPRINT, old))
                assertTrue(inbox.commit(scope, RECENT_ID, FINGERPRINT, recent))
                assertEquals(0L, clearedReceipts(inbox))
            }
        }
    }

    private fun clearedReceipts(inbox: AndroidSmsInbox): Long =
        DatabaseUtils.longForQuery(
            inbox.readableDatabase,
            "SELECT count(*) FROM sms_receipt WHERE message_id = ? AND fingerprint = ? AND protected_event = ''",
            arrayOf(OLD_ID, FINGERPRINT),
        )

    private fun sms(
        address: String,
        occurredAt: Instant,
        body: String,
    ): SmsEvent =
        SmsEvent(
            SmsEvent.VERSION,
            SmsSim(0, "00000000-0000-0000-0000-000000003309"),
            address,
            SmsDirection.Incoming,
            occurredAt,
            body,
        )
}

private const val OLD_ID = "00000000-0000-0000-0000-000000309901"
private const val RECENT_ID = "00000000-0000-0000-0000-000000309902"
private const val FINGERPRINT = "mirrorline-retention-fixture"
private const val EXPIRED_SENDER = "+12025550991"
private const val RECENT_SENDER = "+12025550992"
