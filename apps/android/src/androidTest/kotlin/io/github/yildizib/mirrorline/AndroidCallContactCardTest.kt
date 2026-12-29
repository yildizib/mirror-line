package io.github.yildizib.mirrorline

import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

/** The received call contact is kept once per number, encrypted, and never inside the call history rows. */
class AndroidCallContactCardTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "mirrorline-call-contact-${UUID.randomUUID()}"
    private val database = "$name.db"
    private val protection = AndroidKeystoreBox(name)
    private val now = Clock.System.now()
    private val scope = "scope-a"
    private val number = "+10000000001"
    private val sim = CallSim(0, "00000000-0000-4000-8000-000000000003")
    private val photo = ContactPhoto("image/jpeg", 8, 8, byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 9))

    private fun store() = AndroidCallStore(context, database, protection)

    private fun call(
        card: ContactCard?,
        at: Instant = now,
        caller: String? = number,
        id: String = UUID.randomUUID().toString(),
    ) = IncomingCallEvent(
        IncomingCallId("00000000-0000-4000-8000-000000000001", id, sim),
        0,
        at,
        IncomingCallState.Ringing,
        caller,
        contact = card,
    )

    private fun AndroidCallStore.commit(
        event: IncomingCallEvent,
        on: String = scope,
    ) = commit(on, UUID.randomUUID().toString(), "f".repeat(64), event)

    private fun cardCount(store: AndroidCallStore) =
        DatabaseUtils.longForQuery(store.readableDatabase, "SELECT count(*) FROM call_contact", null)

    @After
    fun cleanUp() {
        context.deleteDatabase(database)
        protection.clear()
    }

    @Test
    fun theReceivedContactComesBackWithTheCallButIsNotInTheHistoryRow() {
        store().use { store ->
            val event = call(ContactCard("Test Person", photo))
            assertEquals(CallReceipt.Advanced, store.commit(event))
            assertEquals(listOf(event), store.history(scope))
            val raw =
                store.readableDatabase.rawQuery("SELECT * FROM call_history", null).use { rows ->
                    buildString { while (rows.moveToNext()) append(rows.getString(2)) }
                }
            assertFalse("Test Person" in raw)
            val cards =
                store.readableDatabase.rawQuery("SELECT * FROM call_contact", null).use { rows ->
                    buildString {
                        while (rows.moveToNext()) for (i in 0 until rows.columnCount) append(rows.getString(i))
                    }
                }
            assertFalse("Test Person" in cards)
            assertFalse(number in cards)
        }
    }

    @Test
    fun theSameCallSentAgainIsKnownNotAConflict() {
        store().use { store ->
            val event = call(ContactCard("Test Person", null))
            assertEquals(CallReceipt.Advanced, store.commit(event))
            assertEquals(CallReceipt.Known, store.commit(event))
        }
    }

    @Test
    fun theNewestCallWinsForEveryCallOfThatNumber() {
        store().use { store ->
            store.commit(call(ContactCard("Older", null), now - 3.hours))
            store.commit(call(ContactCard("Newer", null), now - 1.hours))
            store.commit(call(ContactCard("Oldest", null), now - 5.hours))
            store.commit(call(null, now))
            assertEquals(setOf("Newer"), store.history(scope).mapNotNull { it.contact?.name }.toSet())
            assertEquals(4, store.history(scope).size)
        }
    }

    @Test
    fun cardsAreSeparatedByScopeAndNumber() {
        store().use { store ->
            store.commit(call(ContactCard("Test Person", null)))
            store.commit(call(null, caller = "+10000000002"))
            store.commit(call(null), on = "scope-b")
            assertEquals(1, store.history(scope).count { it.contact != null })
            assertNull(store.history("scope-b").single().contact)
        }
    }

    @Test
    fun aCallWithoutANumberKeepsNoCard() {
        store().use { store ->
            store.commit(call(ContactCard("Test Person", null), caller = null))
            assertNull(store.history(scope).single().contact)
            assertEquals(0L, cardCount(store))
        }
    }

    @Test
    fun deletingTheScopeRemovesItsCardsOnly() {
        store().use { store ->
            store.commit(call(ContactCard("Gone", null)))
            store.commit(call(ContactCard("Kept", null)), on = "scope-b")
            store.deleteContacts(scope)
            assertNull(store.history(scope).single().contact)
            assertEquals(
                "Kept",
                store
                    .history("scope-b")
                    .single()
                    .contact
                    ?.name,
            )
        }
    }

    @Test
    fun theCardGoesWhenTheLastCallOfThatNumberExpires() {
        store().use { store ->
            store.commit(call(ContactCard("Gone", null), now - 1.hours))
            store.commit(call(ContactCard("Kept", null), now - 1.hours, "+10000000002"))
            store.history(scope, now + 91.days)
            assertEquals(0L, cardCount(store))
        }
    }

    @Test
    fun aVersionOneDatabaseUpgradesWithoutLosingHistory() {
        val file = context.getDatabasePath(database)
        file.parentFile?.mkdirs()
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("CREATE TABLE call_grant (scope TEXT, activation TEXT, PRIMARY KEY (scope, activation))")
            db.execSQL(
                "CREATE TABLE call_pending (id TEXT PRIMARY KEY, scope TEXT, activation TEXT, expires INTEGER, " +
                    "payload TEXT, envelope TEXT)",
            )
            db.execSQL("CREATE TABLE call_history (scope TEXT, id TEXT, payload TEXT, PRIMARY KEY (scope, id))")
            db.execSQL("CREATE TABLE call_receipt (scope TEXT, id TEXT, fingerprint TEXT, PRIMARY KEY (scope, id))")
            db.execSQL("INSERT INTO call_receipt VALUES ('s', 'r', 'f')")
            db.version = 1
        }
        store().use { store ->
            val receipts = DatabaseUtils.longForQuery(store.readableDatabase, "SELECT count(*) FROM call_receipt", null)
            assertEquals(1L, receipts)
            val event = call(ContactCard("Test Person", null))
            store.commit(event)
            assertEquals(
                "Test Person",
                store
                    .history(scope)
                    .single()
                    .contact
                    ?.name,
            )
        }
    }
}
