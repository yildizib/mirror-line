package io.github.yildizib.mirrorline

import android.database.sqlite.SQLiteDatabase
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import org.junit.Assert.assertTrue

/** Builds a corrupted payload from the stored one. `seal` encrypts under the row's authenticated context. */
internal typealias HistoryRowReplacement = (stored: String, seal: (ByteArray) -> String) -> String

/** Authentic plaintext that the history decoders reject. */
internal const val UNDECODABLE_HISTORY_PLAINTEXT = """{"kind":"unknown"}"""

/** Flips one ciphertext bit after the GCM nonce so authentication fails. */
internal fun tamperCiphertext(encoded: String): String {
    val decoder = java.util.Base64.getDecoder()
    val encoder = java.util.Base64.getEncoder()
    val bytes = decoder.decode(encoded)
    val index = GCM_NONCE_BYTES + 1
    bytes[index] = (bytes[index].toInt() xor 1).toByte()
    return encoder.encodeToString(bytes)
}

/**
 * Every row of [table] in rowid order, each column read as text. Take it before a failing operation
 * and compare it with a later snapshot; it does not depend on the code under test.
 */
internal fun SQLiteDatabase.rowSnapshot(table: String): List<List<String?>> =
    rawQuery("SELECT * FROM $table ORDER BY rowid", null).use { rows ->
        buildList {
            while (rows.moveToNext()) add(List(rows.columnCount) { index -> rows.getString(index) })
        }
    }

internal fun assertStorageFailure(failure: Throwable?) {
    assertTrue(
        "Expected PairingStorageException but was ${failure?.javaClass?.name}",
        failure is PairingStorageException,
    )
}

private const val GCM_NONCE_BYTES = 12
