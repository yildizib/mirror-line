package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.security.GeneralSecurityException
import java.security.MessageDigest
import kotlin.time.Instant

/**
 * One encrypted contact card per account, Source and number in [table]; SMS and calls each keep their own table.
 * The newest event wins. The number is stored only as a
 * hash, so a card can be found and swept without keeping the number in plain text. The caller owns the transaction.
 */
internal class ContactCards(
    private val protection: AndroidKeystoreBox,
    private val table: String,
    private val context: String,
) {
    fun save(
        database: SQLiteDatabase,
        scope: String,
        address: String?,
        occurredAt: Instant,
        card: ContactCard?,
    ) {
        if (card == null || address == null) return
        val key = key(scope, address)
        val at = occurredAt.toEpochMilliseconds()
        val newest =
            DatabaseUtils.longForQuery(
                database,
                "SELECT coalesce(max(occurred_at), -1) FROM $table WHERE scope = ? AND address_key = ?",
                arrayOf(scope, key),
            )
        if (at < newest) return
        val sealed = protection.encrypt(ContactJson.encode(card).toString().encodeToByteArray(), contextFor(scope, key))
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("address_key", key)
                put("occurred_at", at)
                put("protected_card", sealed)
            }
        database.insertWithOnConflict(table, null, values, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun find(
        database: SQLiteDatabase,
        scope: String,
        address: String,
    ): ContactCard? {
        val key = key(scope, address)
        val query = "SELECT protected_card FROM $table WHERE scope = ? AND address_key = ?"
        val sealed =
            database.rawQuery(query, arrayOf(scope, key)).use { if (it.moveToFirst()) it.getString(0) else null }
        return sealed?.let { open(scope, key, it) }
    }

    fun deleteScope(
        database: SQLiteDatabase,
        scope: String,
    ) {
        database.delete(table, "scope = ?", arrayOf(scope))
    }

    /** Removes the cards of numbers that no retained message of this scope mentions any more. */
    fun dropOrphans(
        database: SQLiteDatabase,
        scope: String,
        liveAddresses: Set<String>,
    ) {
        val keep = liveAddresses.map { key(scope, it) }.toSet()
        val stored =
            database.rawQuery("SELECT address_key FROM $table WHERE scope = ?", arrayOf(scope)).use { rows ->
                buildList { while (rows.moveToNext()) add(rows.getString(0)) }
            }
        for (key in stored.filterNot(keep::contains)) {
            database.delete(table, "scope = ? AND address_key = ?", arrayOf(scope, key))
        }
    }

    // A card that cannot be read is cosmetic: the number is shown instead and history is unaffected.
    private fun open(
        scope: String,
        key: String,
        sealed: String,
    ): ContactCard? =
        try {
            ContactJson.decode(JSONObject(protection.decrypt(sealed, contextFor(scope, key)).decodeToString()))
        } catch (_: GeneralSecurityException) {
            null
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }

    private fun key(
        scope: String,
        address: String,
    ): String = MessageDigest.getInstance("SHA-256").digest("$scope\n$address".encodeToByteArray()).toHexString()

    private fun contextFor(
        scope: String,
        key: String,
    ): ByteArray = JSONArray(listOf(context, scope, key)).toString().encodeToByteArray()

    companion object {
        fun createTable(
            database: SQLiteDatabase,
            table: String,
        ) {
            database.execSQL(
                """
                CREATE TABLE IF NOT EXISTS $table (
                    scope TEXT NOT NULL, address_key TEXT NOT NULL, occurred_at INTEGER NOT NULL,
                    protected_card TEXT NOT NULL,
                    PRIMARY KEY (scope, address_key)
                )
                """.trimIndent(),
            )
        }
    }
}
