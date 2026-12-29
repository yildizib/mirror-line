package io.github.yildizib.mirrorline

import android.content.ContentProviderOperation
import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.database.sqlite.SQLiteException
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.Photo
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.util.UUID
import java.util.concurrent.CountDownLatch
import kotlin.time.Clock

/** Synthetic contacts only, created in the emulator's contacts database and removed afterwards. */
class AndroidSourceContactsTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context = instrumentation.targetContext
    private val created = mutableListOf<Long>()

    @Before
    fun grant() {
        val command = "pm grant ${context.packageName} android.permission.READ_CONTACTS"
        instrumentation.uiAutomation.executeShellCommand(command).close()
        Thread.sleep(500)
    }

    @After
    fun cleanUp() {
        withShell {
            created.forEach {
                context.contentResolver.delete(
                    ContentUris
                        .withAppendedId(
                            ContactsContract.RawContacts.CONTENT_URI,
                            it,
                        ).buildUpon()
                        .appendQueryParameter(ContactsContract.CALLER_IS_SYNCADAPTER, "true")
                        .build(),
                    null,
                    null,
                )
            }
        }
    }

    private fun <T> withShell(block: () -> T): T {
        instrumentation.uiAutomation.adoptShellPermissionIdentity()
        try {
            return block()
        } finally {
            instrumentation.uiAutomation.dropShellPermissionIdentity()
        }
    }

    private fun photoBytes(): ByteArray {
        val pixels = IntArray(96 * 96) { Color.rgb(it % 96 * 2, 40, 120) }
        val out = ByteArrayOutputStream()
        Bitmap.createBitmap(pixels, 96, 96, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, out)
        return out.toByteArray()
    }

    private fun addContact(
        name: String,
        number: String,
        photo: ByteArray? = null,
    ): Long =
        withShell {
            val ops = arrayListOf<ContentProviderOperation>()
            ops +=
                ContentProviderOperation
                    .newInsert(ContactsContract.RawContacts.CONTENT_URI)
                    .withValue(ContactsContract.RawContacts.ACCOUNT_TYPE, null)
                    .withValue(ContactsContract.RawContacts.ACCOUNT_NAME, null)
                    .build()
            ops +=
                ContentProviderOperation
                    .newInsert(ContactsContract.Data.CONTENT_URI)
                    .withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, 0)
                    .withValue(ContactsContract.Data.MIMETYPE, StructuredName.CONTENT_ITEM_TYPE)
                    .withValue(StructuredName.DISPLAY_NAME, name)
                    .build()
            ops +=
                ContentProviderOperation
                    .newInsert(ContactsContract.Data.CONTENT_URI)
                    .withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, 0)
                    .withValue(ContactsContract.Data.MIMETYPE, Phone.CONTENT_ITEM_TYPE)
                    .withValue(Phone.NUMBER, number)
                    .build()
            if (photo != null) {
                ops +=
                    ContentProviderOperation
                        .newInsert(ContactsContract.Data.CONTENT_URI)
                        .withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, 0)
                        .withValue(ContactsContract.Data.MIMETYPE, Photo.CONTENT_ITEM_TYPE)
                        .withValue(Photo.PHOTO, photo)
                        .build()
            }
            val id = ContentUris.parseId(context.contentResolver.applyBatch(ContactsContract.AUTHORITY, ops)[0].uri!!)
            created += id
            id
        }

    private fun contacts(permitted: Boolean = true) = AndroidSourceContacts(context, hasPermission = { permitted })

    @Test
    fun aSavedContactGivesItsNameAndASmallPhoto() {
        addContact("Test Alpha", "+1 650-555-0111", photoBytes())
        val card = contacts().cardFor("+16505550111")
        assertEquals("Test Alpha", card?.name)
        val photo = card?.photo
        assertNotNull(photo)
        assertTrue(photo!!.fitsSendBudget)
    }

    @Test
    fun anotherWritingOfTheSameNumberFindsTheContact() {
        addContact("Test Beta", "(650) 555-0122")
        assertEquals("Test Beta", contacts().cardFor("+16505550122")?.name)
        assertEquals("Test Beta", contacts().cardFor("6505550122")?.name)
        assertEquals("Test Beta", contacts().cardFor("garbage", "+16505550122")?.name)
    }

    @Test
    fun aContactWithoutAPhotoStillGivesTheName() {
        addContact("Test Gamma", "+1 650-555-0133")
        val card = contacts().cardFor("+16505550133")
        assertEquals("Test Gamma", card?.name)
        assertNull(card?.photo)
    }

    @Test
    fun whenSeveralContactsShareANumberTheOldestWins() {
        addContact("Test First", "+1 650-555-0144")
        addContact("Test Second", "+1 650-555-0144")
        assertEquals("Test First", contacts().cardFor("+16505550144")?.name)
    }

    @Test
    fun unknownAlphanumericAndBlankSendersGiveNothing() {
        assertNull(contacts().cardFor("+16505550199"))
        assertNull(contacts().cardFor("BankAlert"))
        assertNull(contacts().cardFor(""))
        assertNull(contacts().cardFor())
    }

    @Test
    fun withoutPermissionNothingIsLookedUpAndNothingCrashes() {
        addContact("Test Delta", "+1 650-555-0155")
        assertNull(contacts(permitted = false).cardFor("+16505550155"))
    }

    private fun contactRow(thumbnail: String?) =
        MatrixCursor(arrayOf("_id", "display_name", "photo_thumb_uri")).apply {
            addRow(arrayOf<Any?>(1L, "Test Epsilon", thumbnail))
        }

    private fun withProviders(
        onQuery: () -> Cursor? = { null },
        onOpen: () -> InputStream? = { null },
    ) = AndroidSourceContacts(
        context,
        query = { _, _ -> onQuery() },
        open = { onOpen() },
        limitMillis = 500,
        hasPermission = { true },
    )

    @Test
    fun aProviderThatFailsGivesTheNumberOnlyWhateverTheFailure() {
        listOf<() -> Throwable>(
            { IllegalArgumentException("bad uri") },
            { IllegalStateException("provider died") },
            { SQLiteException("database locked") },
            { SecurityException("revoked") },
            { UnsupportedOperationException("unexpected") },
        ).forEach { error ->
            assertNull(withProviders(onQuery = { throw error() }).cardFor("+16505550166"))
        }
    }

    private fun brokenStream(error: Throwable) =
        object : InputStream() {
            override fun read(): Int = throw error
        }

    @Test
    fun aPhotoThatCannotBeReadKeepsTheName() {
        val failures =
            listOf<Throwable>(
                FileNotFoundException("gone"),
                IOException("stream broke"),
                IllegalStateException("provider died"),
                SecurityException("revoked"),
            )
        val opens = failures.map { { throw it } } + failures.map { { brokenStream(it) } } + { null }
        opens.forEach { open ->
            val contacts = withProviders(onQuery = { contactRow("content://ml349.photos/thumb") }, onOpen = open)
            val card = contacts.cardFor("+16505550177")
            assertEquals("Test Epsilon", card?.name)
            assertNull(card?.photo)
        }
    }

    @Test
    fun aProviderThatBlocksIsGivenUpOnWithinTheLimit() {
        val release = CountDownLatch(1)
        try {
            val started = System.nanoTime()
            assertNull(
                withProviders(onQuery = {
                    release.await()
                    null
                }).cardFor("+16505550188"),
            )
            val tookMillis = (System.nanoTime() - started) / 1_000_000
            assertTrue("took $tookMillis ms", tookMillis < 3_000)
        } finally {
            release.countDown()
        }
    }

    @Test
    fun aFailedLookupStillStoresTheSmsWithNumberAndBody() {
        val name = "mirrorline-contact-outbox-${UUID.randomUUID()}"
        val protector = AndroidKeystoreBox(name)
        val scope = SmsGrantScope("challenge", consentRevision = 2, lifecycleRevision = 1)
        val line = AndroidSmsLine(slot = 0, subscriptionId = 1, cardId = 2)
        val now = Clock.System.now()
        try {
            AndroidSmsOutbox(context, protector, "$name.db").use { outbox ->
                val sim = outbox.activate(line)
                outbox.grant(scope, line.slot)
                val failed = withProviders(onQuery = { throw IllegalStateException("provider died") })
                val card = failed.cardFor("+16505550166")
                val event = SmsEvent(SmsEvent.VERSION, sim, "+16505550166", SmsDirection.Incoming, now, "Body", card)
                val id = UUID.randomUUID().toString()
                val expiresAt = (now + smsQueueLifetime).toEpochMilliseconds()
                assertTrue(outbox.capture(scope.challenge, scope.lifecycleRevision, id, event, expiresAt))
                val pending = outbox.pending(scope, now.toEpochMilliseconds()).single()
                val stored = SmsEventJson.decodeStored(outbox.payload(scope.challenge, pending))!!
                assertEquals("+16505550166", stored.peerAddress)
                assertEquals("Body", stored.body)
                assertNull(stored.contact)
            }
        } finally {
            context.deleteDatabase("$name.db")
            protector.clear()
        }
    }
}
