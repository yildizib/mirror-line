package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryEntry
import io.github.yildizib.mirrorline.sms.domain.smsConversations
import org.json.JSONArray

private const val RECEIPT_CONTEXT = "mirrorline/sms/receipt/1"

internal class AndroidSmsInbox(
    context: Context,
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-sms-history"),
    databaseName: String = "sms-history.db",
) : SQLiteOpenHelper(context, databaseName, null, 1) {
    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL(
            """
            CREATE TABLE sms_receipt (
                scope TEXT NOT NULL, message_id TEXT NOT NULL, fingerprint TEXT NOT NULL, protected_event TEXT NOT NULL,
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
        error("Missing SMS history database migration from $oldVersion to $newVersion.")
    }

    fun commit(
        scope: String,
        messageId: String,
        fingerprint: String,
        event: SmsEvent,
    ): Boolean {
        val context = smsReceiptContext(scope, messageId, fingerprint)
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("message_id", messageId)
                put("fingerprint", fingerprint)
                put("protected_event", protection.encrypt(SmsEventJson.encode(event), context))
            }
        val db = writableDatabase
        db.insertWithOnConflict("sms_receipt", null, values, SQLiteDatabase.CONFLICT_IGNORE)
        return DatabaseUtils.longForQuery(
            db,
            "SELECT count(*) FROM sms_receipt WHERE scope = ? AND message_id = ? AND fingerprint = ?",
            arrayOf(scope, messageId, fingerprint),
        ) == 1L
    }

    fun conversations(
        scopes: List<SmsHistoryScope>,
        query: String = "",
    ): List<SmsConversation> = smsConversations(scopes.distinct().flatMap(::history), query)

    private fun history(scope: SmsHistoryScope): List<SmsHistoryEntry> {
        val storage = scope.storageKey
        return readableDatabase
            .rawQuery(
                "SELECT message_id, fingerprint, protected_event FROM sms_receipt WHERE scope = ?",
                arrayOf(storage),
            ).use { rows ->
                buildList {
                    while (rows.moveToNext()) {
                        val id = rows.getString(0)
                        val context = smsReceiptContext(storage, id, rows.getString(1))
                        val event = SmsEventJson.decodeStored(protection.decrypt(rows.getString(2), context))
                        checkNotNull(event) { "Invalid protected SMS receipt." }
                        add(SmsHistoryEntry(scope.sourceId, id, event))
                    }
                }
            }
    }
}

internal val SmsHistoryScope.storageKey: String
    get() = "${local.accountId}:${local.deviceId}:${local.generation}:$challengeId:$sourceId"

internal fun smsReceiptContext(
    scope: String,
    messageId: String,
    fingerprint: String,
): ByteArray = JSONArray(listOf(RECEIPT_CONTEXT, scope, messageId, fingerprint)).toString().encodeToByteArray()
