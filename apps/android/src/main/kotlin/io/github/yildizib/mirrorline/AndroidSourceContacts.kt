package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.ContactsContract.PhoneLookup
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import java.io.IOException

private const val MAX_THUMBNAIL_BYTES = 1024 * 1024

/**
 * Looks up the saved name and thumbnail for a number in this phone's contacts. Without the contacts permission it
 * finds nothing, so the event carries the number only. Nothing here logs a number, a name or an image.
 */
internal class AndroidSourceContacts(
    private val context: Context,
    private val hasPermission: () -> Boolean = {
        context.checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED
    },
) {
    /** Tries each writing of the number in turn; the first saved contact wins. */
    fun cardFor(vararg numbers: String): ContactCard? {
        if (!hasPermission()) return null
        return try {
            numbers.asSequence().filter(String::looksLikePhoneNumber).firstNotNullOfOrNull(::lookup)
        } catch (_: SecurityException) {
            // The permission can be revoked while a lookup is running.
            null
        }
    }

    // The lowest contact ID wins, so the choice does not depend on provider order.
    private fun lookup(number: String): ContactCard? {
        val uri =
            PhoneLookup.CONTENT_FILTER_URI
                .buildUpon()
                .appendPath(number)
                .build()
        val columns = arrayOf(PhoneLookup._ID, PhoneLookup.DISPLAY_NAME, PhoneLookup.PHOTO_THUMBNAIL_URI)
        return context.contentResolver
            .query(uri, columns, null, null, null)
            ?.use { rows ->
                val found = mutableListOf<Triple<Long, String, String?>>()
                while (rows.moveToNext()) {
                    val name = rows.getString(1)?.let(ContactCard::cleanName)
                    if (name != null) found += Triple(rows.getLong(0), name, rows.getString(2))
                }
                found.minByOrNull { it.first }
            }?.let { (_, name, thumbnail) -> ContactCard(name, thumbnail?.let(::photo)) }
    }

    private fun photo(thumbnail: String): ContactPhoto? =
        try {
            context.contentResolver
                .openInputStream(Uri.parse(thumbnail))
                ?.use { input ->
                    input.readNBytes(MAX_THUMBNAIL_BYTES + 1)
                }?.let(ContactPhotoEncoder::encode)
        } catch (_: IOException) {
            null
        }
}
