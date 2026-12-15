package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import android.database.sqlite.SQLiteOpenHelper
import java.io.IOException

private const val DELIVERY_DATABASE = "encrypted-delivery.db"

internal class AndroidDeliveryStore(
    context: Context,
) : SQLiteOpenHelper(context, DELIVERY_DATABASE, null, 1) {
    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL("CREATE TABLE outbox (scope TEXT PRIMARY KEY, envelope TEXT NOT NULL)")
        database.execSQL(
            """
            CREATE TABLE inbox (
                scope TEXT NOT NULL, message_id TEXT NOT NULL, envelope TEXT NOT NULL, status BLOB NOT NULL,
                PRIMARY KEY (scope, message_id)
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        error("Missing delivery database migration from $oldVersion to $newVersion.")
    }

    fun pending(scope: String): String? =
        readableDatabase
            .query("outbox", arrayOf("envelope"), "scope = ?", arrayOf(scope), null, null, null)
            .use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    fun queue(
        scope: String,
        envelope: String,
    ): String {
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("envelope", envelope)
            }
        writableDatabase.insertWithOnConflict("outbox", null, values, SQLiteDatabase.CONFLICT_IGNORE)
        return checkNotNull(pending(scope))
    }

    fun removePending(
        scope: String,
        envelope: String,
    ) {
        writableDatabase.delete("outbox", "scope = ? AND envelope = ?", arrayOf(scope, envelope))
    }

    fun discardOtherStatusEnvelopes(
        base: String,
        keep: String,
    ) {
        val prefix = "$base:"
        val filter = "scope != ? AND (scope = ? OR substr(scope, 1, ?) = ?)"
        writableDatabase.delete("outbox", filter, arrayOf(keep, base, prefix.length.toString(), prefix))
    }

    fun commitStatus(
        scope: String,
        message: String,
        envelope: String,
        status: ByteArray,
    ): Boolean {
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("message_id", message)
                put("envelope", envelope)
                put("status", status)
            }
        val db = writableDatabase
        db.insertWithOnConflict("inbox", null, values, SQLiteDatabase.CONFLICT_IGNORE)
        return DatabaseUtils.longForQuery(
            db,
            "SELECT count(*) FROM inbox WHERE scope = ? AND message_id = ? AND envelope = ?",
            arrayOf(scope, message, envelope),
        ) == 1L
    }

    fun clearOutbox() {
        try {
            writableDatabase.delete("outbox", null, null)
        } catch (cause: SQLiteException) {
            throw IOException("Could not clear local delivery records.", cause)
        }
    }
}
