package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.provider.ContactsContract.PhoneLookup
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.ExecutionException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

private const val MAX_THUMBNAIL_BYTES = 1024 * 1024
private const val READ_CHUNK = 8 * 1024
private const val LOOKUP_LIMIT_MILLIS = 2_000L

/**
 * Looks up the saved name and thumbnail for a number in this phone's contacts. Without the contacts permission it
 * finds nothing, so the event carries the number only. Nothing here logs a number, a name or an image.
 */
internal class AndroidSourceContacts(
    private val context: Context,
    private val query: (Uri, Array<String>) -> Cursor? = { uri, columns ->
        context.contentResolver.query(uri, columns, null, null, null)
    },
    private val open: (Uri) -> InputStream? = context.contentResolver::openInputStream,
    private val limitMillis: Long = LOOKUP_LIMIT_MILLIS,
    private val hasPermission: () -> Boolean = {
        context.checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED
    },
) {
    /**
     * Tries each writing of the number in turn; the first saved contact wins. The whole lookup, photo included,
     * has [limitMillis] to finish. A provider that fails or stalls gives the number only, never an exception.
     */
    fun cardFor(vararg numbers: String): ContactCard? {
        if (!hasPermission()) return null
        val task = lookups.submit<ContactCard?> { find(numbers) }
        return try {
            task.get(limitMillis, TimeUnit.MILLISECONDS)
        } catch (_: TimeoutException) {
            task.cancel(true)
            null
        } catch (_: ExecutionException) {
            null
        } catch (_: InterruptedException) {
            task.cancel(true)
            Thread.currentThread().interrupt()
            null
        }
    }

    // Any provider failure, including a permission revoked mid-lookup, means "no contact" and never loses the SMS.
    @Suppress("TooGenericExceptionCaught")
    private fun find(numbers: Array<out String>): ContactCard? =
        try {
            numbers.asSequence().filter(String::looksLikePhoneNumber).firstNotNullOfOrNull(::lookup)
        } catch (_: RuntimeException) {
            null
        }

    // The lowest contact ID wins, so the choice does not depend on provider order.
    private fun lookup(number: String): ContactCard? {
        val uri =
            PhoneLookup.CONTENT_FILTER_URI
                .buildUpon()
                .appendPath(number)
                .build()
        val columns = arrayOf(PhoneLookup._ID, PhoneLookup.DISPLAY_NAME, PhoneLookup.PHOTO_THUMBNAIL_URI)
        return query(uri, columns)
            ?.use { rows ->
                val found = mutableListOf<Triple<Long, String, String?>>()
                while (rows.moveToNext()) {
                    val name = rows.getString(1)?.let(ContactCard::cleanName)
                    if (name != null) found += Triple(rows.getLong(0), name, rows.getString(2))
                }
                found.minByOrNull { it.first }
            }?.let { (_, name, thumbnail) -> ContactCard(name, thumbnail?.let(::photo)) }
    }

    // A photo that cannot be read keeps the name and drops only the photo.
    @Suppress("TooGenericExceptionCaught")
    private fun photo(thumbnail: String): ContactPhoto? =
        try {
            open(Uri.parse(thumbnail))?.use { ContactPhotoEncoder.encode(it.readAtMost(MAX_THUMBNAIL_BYTES + 1)) }
        } catch (_: IOException) {
            null
        } catch (_: RuntimeException) {
            null
        }

    // InputStream.readNBytes(int) needs API 33, and this app supports API 26.
    private fun InputStream.readAtMost(limit: Int): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(READ_CHUNK)
        while (out.size() < limit) {
            val count = read(buffer, 0, minOf(buffer.size, limit - out.size()))
            if (count < 0) break
            out.write(buffer, 0, count)
        }
        return out.toByteArray()
    }

    private companion object {
        // Daemon threads, so a provider that never answers cannot keep the process alive.
        val lookups: ExecutorService =
            Executors.newCachedThreadPool { task -> Thread(task, "mirrorline-contacts").apply { isDaemon = true } }
    }
}
