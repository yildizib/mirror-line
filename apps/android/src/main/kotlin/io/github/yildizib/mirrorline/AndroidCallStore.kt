package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import org.json.JSONArray
import java.util.UUID

internal data class CallCaptureScope(
    val challenge: String,
    val consent: Long,
    val lifecycle: Long,
) {
    val key: String get() = "$challenge:$consent:$lifecycle"
}

internal data class PendingCall(
    val id: String,
    val event: IncomingCallEvent,
    val expires: Long,
    val envelope: String?,
)

@Suppress("TooManyFunctions") // The grant, outbox, and history each have one transaction owner.
internal class AndroidCallStore(
    context: Context,
    name: String = "mirrored-calls.db",
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-calls"),
) : SQLiteOpenHelper(context, name, null, 1) {
    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL("CREATE TABLE call_grant (scope TEXT, activation TEXT, PRIMARY KEY (scope, activation))")
        database.execSQL(
            """
            CREATE TABLE call_pending (
                id TEXT PRIMARY KEY, scope TEXT, activation TEXT, expires INTEGER, payload TEXT, envelope TEXT
            )
            """.trimIndent(),
        )
        database.execSQL(
            "CREATE TABLE call_history (scope TEXT, id TEXT, payload TEXT, PRIMARY KEY (scope, id))",
        )
        database.execSQL(
            "CREATE TABLE call_receipt (scope TEXT, id TEXT, fingerprint TEXT, PRIMARY KEY (scope, id))",
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        error("Missing call store migration from $oldVersion to $newVersion.")
    }

    fun granted(
        scope: CallCaptureScope,
        sim: CallSim,
    ): Boolean = readableDatabase.hasGrant(scope, sim)

    fun grant(
        scope: CallCaptureScope,
        sim: CallSim,
        enabled: Boolean,
    ) {
        val args = arrayOf(scope.key, sim.activationId)
        if (enabled) {
            writableDatabase.execSQL("INSERT OR IGNORE INTO call_grant VALUES (?, ?)", args)
        } else {
            writableDatabase.transaction {
                val activation = "scope = ? AND activation = ?"
                delete("call_grant", activation, args)
                delete("call_pending", activation, args)
            }
        }
    }

    fun capture(
        scope: CallCaptureScope,
        event: IncomingCallEvent,
        expires: Long,
    ) {
        writableDatabase.transaction {
            if (hasGrant(scope, event.call.sim)) {
                val id = UUID.randomUUID().toString()
                val payload = seal("pending", scope.key, id, event)
                execSQL(
                    "INSERT INTO call_pending VALUES (?, ?, ?, ?, ?, NULL)",
                    arrayOf<Any>(id, scope.key, event.call.sim.activationId, expires, payload),
                )
            }
        }
    }

    fun pending(
        scope: CallCaptureScope,
        now: Long,
    ): List<PendingCall> =
        writableDatabase.transaction {
            delete("call_pending", "expires <= ?", arrayOf(now.toString()))
            rawQuery(
                "SELECT id, payload, expires, envelope FROM call_pending WHERE scope = ? ORDER BY rowid LIMIT ?",
                arrayOf(scope.key, CALL_BATCH_SIZE.toString()),
            ).use { rows ->
                buildList {
                    while (rows.moveToNext()) {
                        val id = rows.getString(0)
                        val event = open("pending", scope.key, id, rows.getString(1))
                        add(PendingCall(id, event, rows.getLong(2), rows.getString(ENVELOPE_COLUMN)))
                    }
                }
            }
        }

    fun saveEnvelope(
        id: String,
        envelope: String,
    ): Boolean {
        val values = ContentValues().apply { put("envelope", envelope) }
        return writableDatabase.update("call_pending", values, "id = ? AND envelope IS NULL", arrayOf(id)) == 1
    }

    fun uploaded(id: String) {
        writableDatabase.delete("call_pending", "id = ?", arrayOf(id))
    }

    fun commit(
        scope: String,
        receipt: String,
        fingerprint: String,
        event: IncomingCallEvent,
    ): Boolean =
        writableDatabase.transaction {
            val known = lookup("SELECT fingerprint FROM call_receipt WHERE scope = ? AND id = ?", scope, receipt)
            if (known != null) return@transaction known == fingerprint
            val callId = event.historyId()
            val previous =
                lookup("SELECT payload FROM call_history WHERE scope = ? AND id = ?", scope, callId)
                    ?.let { open("history", scope, callId, it) }
            if (previous?.revision == event.revision && previous != event) return@transaction false
            if (previous == null || event.advances(previous)) {
                val protected = seal("history", scope, callId, event)
                execSQL("INSERT OR REPLACE INTO call_history VALUES (?, ?, ?)", arrayOf(scope, callId, protected))
            }
            execSQL("INSERT INTO call_receipt VALUES (?, ?, ?)", arrayOf(scope, receipt, fingerprint))
            true
        }

    fun history(scope: String): List<IncomingCallEvent> =
        readableDatabase
            .rawQuery("SELECT id, payload FROM call_history WHERE scope = ?", arrayOf(scope))
            .use { rows ->
                buildList {
                    while (rows.moveToNext()) add(open("history", scope, rows.getString(0), rows.getString(1)))
                }
            }

    fun clearSource() {
        writableDatabase.transaction {
            delete("call_grant", null, null)
            delete("call_pending", null, null)
        }
    }

    private fun seal(
        kind: String,
        scope: String,
        id: String,
        event: IncomingCallEvent,
    ): String = protection.encrypt(CallEventJson.encode(event), callContext(kind, scope, id))

    private fun open(
        kind: String,
        scope: String,
        id: String,
        payload: String,
    ): IncomingCallEvent = checkNotNull(CallEventJson.decode(protection.decrypt(payload, callContext(kind, scope, id))))
}

private fun SQLiteDatabase.hasGrant(
    scope: CallCaptureScope,
    sim: CallSim,
): Boolean {
    val query = "SELECT activation FROM call_grant WHERE scope = ? AND activation = ?"
    return lookup(query, scope.key, sim.activationId) != null
}

private const val CALL_BATCH_SIZE = 32
private const val ENVELOPE_COLUMN = 3

private fun SQLiteDatabase.lookup(
    sql: String,
    first: String,
    second: String,
): String? = rawQuery(sql, arrayOf(first, second)).use { if (it.moveToFirst()) it.getString(0) else null }

private fun callContext(
    kind: String,
    scope: String,
    id: String,
): ByteArray = JSONArray(listOf("mirrorline/call/1", kind, scope, id)).toString().encodeToByteArray()

private fun IncomingCallEvent.historyId(): String = "${call.callId}:${call.sim.activationId}"
