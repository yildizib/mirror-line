package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import org.json.JSONArray
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days
import kotlin.time.Instant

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

internal enum class CallReceipt { Advanced, Known, Conflict }

@Suppress("TooManyFunctions") // The grant, outbox, and history each have one transaction owner.
internal class AndroidCallStore(
    context: Context,
    name: String = "mirrored-calls.db",
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-calls"),
) : SQLiteOpenHelper(context, name, null, CALL_STORE_VERSION) {
    private val cards = ContactCards(protection, CONTACT_TABLE, "mirrorline/call/contact/1")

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
        ContactCards.createTable(database, CONTACT_TABLE)
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(oldVersion == 1 && newVersion == CALL_STORE_VERSION) {
            "Missing call store migration from $oldVersion to $newVersion."
        }
        ContactCards.createTable(database, CONTACT_TABLE)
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
                        val event = open("pending", scope.key, id, rows.requireText(1, "pending payload"))
                        val expires = if (rows.isNull(2)) EXPIRED_WITHOUT_EXPIRY else rows.getLong(2)
                        add(PendingCall(id, event, expires, rows.getString(ENVELOPE_COLUMN)))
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
    ): CallReceipt =
        writableDatabase.transaction {
            val known =
                storedValue(
                    "SELECT fingerprint FROM call_receipt WHERE scope = ? AND id = ?",
                    scope,
                    receipt,
                    "receipt fingerprint",
                )
            if (known != null) return@transaction known.replay(fingerprint)
            val callId = event.historyId()
            val storedPayload = lookup("SELECT payload FROM call_history WHERE scope = ? AND id = ?", scope, callId)
            val previous = storedPayload?.let { open("history", scope, callId, it) }
            // The contact is kept once per number, not in every history row.
            val bare = event.copy(contact = null)
            if (previous?.revision == event.revision && previous != bare) return@transaction CallReceipt.Conflict
            val advances = event.canStoreAfter(previous)
            if (advances) {
                cards.save(this, scope, event.caller, event.observedAt, event.contact)
                val protected = seal("history", scope, callId, bare)
                execSQL("INSERT OR REPLACE INTO call_history VALUES (?, ?, ?)", arrayOf(scope, callId, protected))
            }
            execSQL("INSERT INTO call_receipt VALUES (?, ?, ?)", arrayOf(scope, receipt, fingerprint))
            if (advances) CallReceipt.Advanced else CallReceipt.Known
        }

    fun history(
        scope: String,
        now: Instant = Clock.System.now(),
    ): List<IncomingCallEvent> =
        writableDatabase.transaction {
            val cutoff = now - callHistoryRetention
            val expired = mutableListOf<String>()
            val retained =
                rawQuery(
                    "SELECT id, payload FROM call_history WHERE scope = ?",
                    arrayOf(scope),
                ).use { rows ->
                    buildList {
                        while (rows.moveToNext()) {
                            val id = rows.getString(0)
                            val event = open("history", scope, id, rows.requireText(1, "history payload"))
                            if (event.observedAt < cutoff) expired.add(id) else add(event)
                        }
                    }
                }
            expired.forEach { id -> delete("call_history", "scope = ? AND id = ?", arrayOf(scope, id)) }
            if (expired.isNotEmpty()) cards.dropOrphans(this, scope, retained.mapNotNull { it.caller }.toSet())
            retained.map { event -> event.caller?.let { event.copy(contact = cards.find(this, scope, it)) } ?: event }
        }

    /** Removes every received call contact of one link, for example when that link or account is removed. */
    fun deleteContacts(scope: String) = cards.deleteScope(writableDatabase, scope)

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
    ): IncomingCallEvent {
        val plaintext =
            try {
                protection.decrypt(payload, callContext(kind, scope, id))
            } catch (cause: IllegalArgumentException) {
                throw PairingStorageException(cause)
            }
        return CallEventJson.decode(plaintext)
            ?: throw PairingStorageException(IllegalStateException("Stored call $kind row cannot be decoded."))
    }
}

private fun SQLiteDatabase.hasGrant(
    scope: CallCaptureScope,
    sim: CallSim,
): Boolean {
    val query = "SELECT activation FROM call_grant WHERE scope = ? AND activation = ?"
    return lookup(query, scope.key, sim.activationId) != null
}

private const val CALL_BATCH_SIZE = 32
private const val CALL_STORE_VERSION = 2
private const val CONTACT_TABLE = "call_contact"

/**
 * Expiry given to a pending row whose stored expiry is NULL. Zero is already expired, so upload skips the row
 * and never sends it. The expiry sweep (`expires <= ?`) does not match NULL, so the row is left unchanged,
 * as it was on develop, and it does not stop later calls in the same scope.
 */
private const val EXPIRED_WITHOUT_EXPIRY = 0L
private const val ENVELOPE_COLUMN = 3
private val callHistoryRetention = 90.days

private fun String.replay(digest: String) = if (this == digest) CallReceipt.Known else CallReceipt.Conflict

private fun IncomingCallEvent.canStoreAfter(previous: IncomingCallEvent?): Boolean =
    observedAt >= Clock.System.now() - callHistoryRetention && (previous == null || advances(previous))

private fun SQLiteDatabase.lookup(
    sql: String,
    first: String,
    second: String,
): String? = rawQuery(sql, arrayOf(first, second)).use { if (it.moveToFirst()) it.getString(0) else null }

/** Null only when no row matches; a matching row whose value is NULL is corrupt, not absent. */
private fun SQLiteDatabase.storedValue(
    sql: String,
    first: String,
    second: String,
    what: String,
): String? =
    rawQuery(sql, arrayOf(first, second)).use { rows ->
        if (rows.moveToFirst()) rows.requireText(0, what) else null
    }

private fun Cursor.requireText(
    index: Int,
    what: String,
): String = getString(index) ?: throw PairingStorageException(IllegalStateException("Stored call $what is missing."))

private fun callContext(
    kind: String,
    scope: String,
    id: String,
): ByteArray = JSONArray(listOf("mirrorline/call/1", kind, scope, id)).toString().encodeToByteArray()

private fun IncomingCallEvent.historyId(): String = "${call.callId}:${call.sim.activationId}"
