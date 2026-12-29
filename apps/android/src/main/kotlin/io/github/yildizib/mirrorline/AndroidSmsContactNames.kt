package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.provider.ContactsContract.PhoneLookup

internal class AndroidSmsContactNames(
    private val context: Context,
) {
    fun matchingAddresses(
        addresses: Sequence<String>,
        term: String,
    ): Set<String> {
        val permission = context.checkSelfPermission(Manifest.permission.READ_CONTACTS)
        if (term.isEmpty() || permission != PackageManager.PERMISSION_GRANTED) {
            return emptySet()
        }
        return try {
            addresses.distinct().filter { it.looksLikePhoneNumber() && matchesName(it, term) }.toSet()
        } catch (_: SecurityException) {
            // Android permission can be revoked while a search is in progress.
            emptySet()
        }
    }

    private fun matchesName(
        number: String,
        term: String,
    ): Boolean {
        val uri =
            PhoneLookup.CONTENT_FILTER_URI
                .buildUpon()
                .appendPath(number)
                .build()
        return context.contentResolver.query(uri, arrayOf(PhoneLookup.DISPLAY_NAME), null, null, null)?.use { rows ->
            var matches = false
            while (!matches && rows.moveToNext()) {
                matches = rows.getString(0)?.contains(term, ignoreCase = true) == true
            }
            matches
        } ?: false
    }
}

internal fun String.looksLikePhoneNumber(): Boolean = any { it.isDigit() } && all { it.isDigit() || it in "+-(). " }
