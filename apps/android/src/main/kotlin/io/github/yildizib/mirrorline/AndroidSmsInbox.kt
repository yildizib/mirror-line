package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryEntry
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.smsConversations
import org.json.JSONArray
import java.io.IOException
import kotlin.time.Clock
import kotlin.time.Instant

private const val RECEIPT_CONTEXT = "mirrorline/sms/receipt/1"
private const val RETENTION_KEY = "retention"

internal class AndroidSmsInbox(
    context: Context,
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-sms-history"),
    databaseName: String = "sms-history.db",
    private val now: () -> Instant = Clock.System::now,
) : SQLiteOpenHelper(context, databaseName, null, 1) {
    private val preferences = context.getSharedPreferences("$databaseName-settings", Context.MODE_PRIVATE)

    fun retention(): SmsHistoryRetention =
        SmsHistoryRetention.entries.firstOrNull { it.name == preferences.getString(RETENTION_KEY, null) }
            ?: SmsHistoryRetention.Default

    fun setRetention(value: SmsHistoryRetention) {
        if (!preferences.edit().putString(RETENTION_KEY, value.name).commit()) {
            throw PairingStorageException(IOException("Could not save SMS history retention."))
        }
    }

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
        val expired = retention().expires(event.occurredAt, now())
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("message_id", messageId)
                put("fingerprint", fingerprint)
                val context = smsReceiptContext(scope, messageId, fingerprint)
                put("protected_event", if (expired) "" else protection.encrypt(SmsEventJson.encode(event), context))
            }
        return writableDatabase.transaction {
            insertWithOnConflict("sms_receipt", null, values, SQLiteDatabase.CONFLICT_IGNORE)
            val identity = arrayOf(scope, messageId, fingerprint)
            if (expired) expireReceipt(identity)
            DatabaseUtils.longForQuery(this, "SELECT count(*) FROM sms_receipt WHERE $RECEIPT_IDENTITY", identity) == 1L
        }
    }

    fun conversations(
        scopes: List<SmsHistoryScope>,
        query: String = "",
    ): List<SmsConversation> {
        val policy = retention()
        val checkedAt = now()
        return smsConversations(scopes.distinct().flatMap { history(it, policy, checkedAt) }, query)
    }

    private fun history(
        scope: SmsHistoryScope,
        policy: SmsHistoryRetention,
        now: Instant,
    ): List<SmsHistoryEntry> {
        val storage = scope.storageKey
        return writableDatabase.transaction {
            val expired = mutableListOf<Array<String>>()
            val history =
                rawQuery(
                    """
                    SELECT message_id, fingerprint, protected_event
                    FROM sms_receipt WHERE scope = ? AND protected_event <> ''
                    """.trimIndent(),
                    arrayOf(storage),
                ).use { rows ->
                    buildList {
                        while (rows.moveToNext()) {
                            val id = rows.getString(0)
                            val fingerprint = rows.getString(1)
                            val context = smsReceiptContext(storage, id, fingerprint)
                            val event = SmsEventJson.decodeStored(protection.decrypt(rows.getString(2), context))
                            checkNotNull(event) { "Invalid protected SMS receipt." }
                            if (policy.expires(event.occurredAt, now)) {
                                expired.add(arrayOf(storage, id, fingerprint))
                            } else {
                                add(SmsHistoryEntry(scope.sourceId, id, event))
                            }
                        }
                    }
                }
            expired.forEach { expireReceipt(it) }
            history
        }
    }
}

private const val RECEIPT_IDENTITY = "scope = ? AND message_id = ? AND fingerprint = ?"

private fun SQLiteDatabase.expireReceipt(identity: Array<String>) {
    // The payload is removed; the authenticated envelope fingerprint still prevents replay.
    execSQL("UPDATE sms_receipt SET protected_event = '' WHERE $RECEIPT_IDENTITY AND protected_event <> ''", identity)
}

internal val SmsHistoryScope.storageKey: String
    get() = "${local.accountId}:${local.deviceId}:${local.generation}:$challengeId:$sourceId"

internal fun smsReceiptContext(
    scope: String,
    messageId: String,
    fingerprint: String,
): ByteArray = JSONArray(listOf(RECEIPT_CONTEXT, scope, messageId, fingerprint)).toString().encodeToByteArray()
