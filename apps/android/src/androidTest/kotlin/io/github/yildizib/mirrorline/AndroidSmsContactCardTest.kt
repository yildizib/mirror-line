package io.github.yildizib.mirrorline

import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsRecordPage
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

/** Synthetic contacts only. The Main keeps one encrypted card per account, Source and number; the latest wins. */
class AndroidSmsContactCardTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "mirrorline-card-test-${UUID.randomUUID()}"
    private val database = "$name.db"
    private val protector = AndroidKeystoreBox(name)
    private val now = Clock.System.now()
    private val number = "+10000000001"
    private val photo = ContactPhoto("image/jpeg", 8, 8, byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 9))
    private val scope = scope("account-a")

    private fun scope(account: String): SmsHistoryScope {
        val device = DeliveryDevice(account, "primary", 1, "key")
        return SmsHistoryScope(device, "challenge", "source")
    }

    private fun inbox(at: Instant = now) = AndroidSmsInbox(context, protector, database) { at }

    private fun sms(
        card: ContactCard?,
        at: Instant = now,
        peer: String = number,
    ) = SmsEvent(
        SmsEvent.VERSION,
        SmsSim(0, "00000000-0000-4000-8000-000000000001"),
        peer,
        SmsDirection.Incoming,
        at,
        "hello",
        card,
    )

    private fun AndroidSmsInbox.commit(
        event: SmsEvent,
        on: SmsHistoryScope = scope,
        id: String = UUID.randomUUID().toString(),
    ) = commit(on.storageKey, id, "f".repeat(64), event)

    @After
    fun cleanUp() {
        context.deleteDatabase(database)
        context.deleteSharedPreferences("$database-settings")
        protector.clear()
    }

    @Test
    fun theReceivedCardIsStoredEncryptedAndNotInTheReceipt() {
        inbox().use { inbox ->
            assertTrue(inbox.commit(sms(ContactCard("Test Person", photo)), id = "message-1"))
            assertEquals(ContactCard("Test Person", photo), inbox.contactFor(scope, number))
            assertNull(inbox.receipt(scope, "message-1")?.event?.contact)
            val raw =
                inbox.readableDatabase.rawQuery("SELECT * FROM sms_contact", null).use { rows ->
                    buildString {
                        while (rows.moveToNext()) {
                            for (i in 0 until rows.columnCount) append(rows.getString(i))
                        }
                    }
                }
            assertFalse("Test Person" in raw)
            assertFalse(number in raw)
        }
    }

    @Test
    fun theNewestEventWinsAndAnOlderOneNeverReplacesIt() {
        inbox().use { inbox ->
            inbox.commit(sms(ContactCard("Newest", null), now - 1.days))
            inbox.commit(sms(ContactCard("Newer", null), now - 12.hours))
            assertEquals("Newer", inbox.contactFor(scope, number)?.name)
            inbox.commit(sms(ContactCard("Older", null), now - 5.days))
            assertEquals("Newer", inbox.contactFor(scope, number)?.name)
            inbox.commit(sms(null, now))
            assertEquals("Newer", inbox.contactFor(scope, number)?.name)
        }
    }

    @Test
    fun aPageLoadsEachDistinctNumberOnce() {
        inbox().use { inbox ->
            val other = "+10000000002"
            inbox.commit(sms(ContactCard("Test Person", photo), now - 3.hours))
            inbox.commit(sms(null, now - 2.hours))
            inbox.commit(sms(null, now - 1.hours))
            inbox.commit(sms(ContactCard("Test Other", null), now - 1.hours, other))
            inbox.commit(sms(null, now - 30.minutes, other))
            val loadsBefore = inbox.contactLoads
            val page = inbox.records(listOf(scope)) as SmsRecordPage.Records
            assertEquals(5, page.records.size)
            assertEquals(2, inbox.contactLoads - loadsBefore)
            assertEquals(
                setOf("Test Person", "Test Other"),
                page.records.mapNotNull { it.sourceContact?.name }.toSet(),
            )
            assertTrue(page.records.all { it.sourceContact != null })
        }
    }

    @Test
    fun cardsAreSeparatedByAccountAndNumber() {
        inbox().use { inbox ->
            inbox.commit(sms(ContactCard("Test Person", null)))
            assertNull(inbox.contactFor(scope("account-b"), number))
            assertNull(inbox.contactFor(scope, "+10000000002"))
        }
    }

    @Test
    fun deletingTheScopeRemovesItsCardsOnly() {
        inbox().use { inbox ->
            inbox.commit(sms(ContactCard("Test Person", null)))
            inbox.commit(sms(ContactCard("Other", null)), scope("account-b"))
            inbox.deleteContacts(scope)
            assertNull(inbox.contactFor(scope, number))
            assertEquals("Other", inbox.contactFor(scope("account-b"), number)?.name)
        }
    }

    @Test
    fun theCardGoesWhenTheLastMessageOfThatNumberExpires() {
        inbox().use { inbox ->
            inbox.commit(sms(ContactCard("Gone", null), now - 20.days))
            inbox.commit(sms(ContactCard("Kept", null), now - 1.days, "+10000000002"))
            inbox.setRetention(SmsHistoryRetention.SevenDays)
            inbox.records(listOf(scope))
            assertNull(inbox.contactFor(scope, number))
            assertEquals("Kept", inbox.contactFor(scope, "+10000000002")?.name)
        }
    }

    @Test
    fun anExpiredEventNeverCreatesACard() {
        inbox().use { inbox ->
            inbox.setRetention(SmsHistoryRetention.SevenDays)
            inbox.commit(sms(ContactCard("Gone", null), now - 20.days))
            assertNull(inbox.contactFor(scope, number))
        }
    }

    @Test
    fun aVersionTwoDatabaseUpgradesWithoutLosingReceipts() {
        val file = context.getDatabasePath(database)
        file.parentFile?.mkdirs()
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL(
                "CREATE TABLE sms_receipt (scope TEXT NOT NULL, message_id TEXT NOT NULL, fingerprint TEXT NOT NULL, " +
                    "protected_event TEXT NOT NULL, is_read INTEGER NOT NULL DEFAULT 0, " +
                    "PRIMARY KEY (scope, message_id))",
            )
            db.execSQL("INSERT INTO sms_receipt VALUES ('s', 'm', 'f', '', 0)")
            db.version = 2
        }
        inbox().use { inbox ->
            val count = DatabaseUtils.longForQuery(inbox.readableDatabase, "SELECT count(*) FROM sms_receipt", null)
            assertEquals(1L, count)
            inbox.commit(sms(ContactCard("Test Person", null)))
            assertEquals("Test Person", inbox.contactFor(scope, number)?.name)
        }
    }

    @Test
    fun aVersionOneDatabaseUpgradesWithoutLosingReceipts() {
        val file = context.getDatabasePath(database)
        file.parentFile?.mkdirs()
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL(
                "CREATE TABLE sms_receipt (scope TEXT NOT NULL, message_id TEXT NOT NULL, fingerprint TEXT NOT NULL, " +
                    "protected_event TEXT NOT NULL, PRIMARY KEY (scope, message_id))",
            )
            db.execSQL("INSERT INTO sms_receipt VALUES ('s', 'm', 'f', '')")
            db.version = 1
        }
        inbox().use { inbox ->
            val count = DatabaseUtils.longForQuery(inbox.readableDatabase, "SELECT count(*) FROM sms_receipt", null)
            assertEquals(1L, count)
            inbox.commit(sms(ContactCard("Test Person", null)))
            assertEquals("Test Person", inbox.contactFor(scope, number)?.name)
        }
    }
}
