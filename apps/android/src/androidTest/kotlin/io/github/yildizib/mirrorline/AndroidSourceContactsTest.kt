package io.github.yildizib.mirrorline

import android.content.ContentProviderOperation
import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.Photo
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.ByteArrayOutputStream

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

    private fun contacts(permitted: Boolean = true) = AndroidSourceContacts(context) { permitted }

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
}
