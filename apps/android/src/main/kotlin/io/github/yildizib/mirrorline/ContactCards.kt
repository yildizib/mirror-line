package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.security.GeneralSecurityException
import java.security.MessageDigest

private const val CONTACT_CONTEXT = "mirrorline/sms/contact/1"

/**
 * One encrypted contact card per account, Source and number; the newest event wins. The number is stored only as a
 * hash, so a card can be found and swept without keeping the number in plain text. The caller owns the transaction.
 */
internal class SmsContactCards(
    private val protection: AndroidKeystoreBox,
) {
    fun save(
        database: SQLiteDatabase,
        scope: String,
        event: SmsEvent,
    ) {
        val card = event.contact
        val address = event.peerAddress
        if (card == null || address == null) return
        val key = key(scope, address)
        val at = event.occurredAt.toEpochMilliseconds()
        val newest =
            DatabaseUtils.longForQuery(
                database,
                "SELECT coalesce(max(occurred_at), -1) FROM sms_contact WHERE scope = ? AND address_key = ?",
                arrayOf(scope, key),
            )
        if (at < newest) return
        val sealed = protection.encrypt(ContactJson.encode(card).toString().encodeToByteArray(), context(scope, key))
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("address_key", key)
                put("occurred_at", at)
                put("protected_card", sealed)
            }
        database.insertWithOnConflict("sms_contact", null, values, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun find(
        database: SQLiteDatabase,
        scope: String,
        address: String,
    ): ContactCard? {
        val key = key(scope, address)
        val query = "SELECT protected_card FROM sms_contact WHERE scope = ? AND address_key = ?"
        val sealed =
            database.rawQuery(query, arrayOf(scope, key)).use { if (it.moveToFirst()) it.getString(0) else null }
        return sealed?.let { open(scope, key, it) }
    }

    fun deleteScope(
        database: SQLiteDatabase,
        scope: String,
    ) {
        database.delete("sms_contact", "scope = ?", arrayOf(scope))
    }

    /** Removes the cards of numbers that no retained message of this scope mentions any more. */
    fun dropOrphans(
        database: SQLiteDatabase,
        scope: String,
        liveAddresses: Set<String>,
    ) {
        val keep = liveAddresses.map { key(scope, it) }.toSet()
        val stored =
            database.rawQuery("SELECT address_key FROM sms_contact WHERE scope = ?", arrayOf(scope)).use { rows ->
                buildList { while (rows.moveToNext()) add(rows.getString(0)) }
            }
        for (key in stored.filterNot(keep::contains)) {
            database.delete("sms_contact", "scope = ? AND address_key = ?", arrayOf(scope, key))
        }
    }

    // A card that cannot be read is cosmetic: the number is shown instead and history is unaffected.
    private fun open(
        scope: String,
        key: String,
        sealed: String,
    ): ContactCard? =
        try {
            ContactJson.decode(JSONObject(protection.decrypt(sealed, context(scope, key)).decodeToString()))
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

    private fun context(
        scope: String,
        key: String,
    ): ByteArray = JSONArray(listOf(CONTACT_CONTEXT, scope, key)).toString().encodeToByteArray()

    companion object {
        fun createTable(database: SQLiteDatabase) {
            database.execSQL(
                """
                CREATE TABLE IF NOT EXISTS sms_contact (
                    scope TEXT NOT NULL, address_key TEXT NOT NULL, occurred_at INTEGER NOT NULL,
                    protected_card TEXT NOT NULL,
                    PRIMARY KEY (scope, address_key)
                )
                """.trimIndent(),
            )
        }
    }
}
