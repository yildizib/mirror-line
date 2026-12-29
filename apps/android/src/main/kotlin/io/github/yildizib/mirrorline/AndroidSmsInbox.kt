package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsRecord
import io.github.yildizib.mirrorline.client.pairing.application.SmsRecordPage
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryEntry
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import io.github.yildizib.mirrorline.sms.domain.SmsReadState
import io.github.yildizib.mirrorline.sms.domain.smsConversations
import org.json.JSONArray
import java.io.IOException
import kotlin.time.Clock
import kotlin.time.Instant

private const val RECEIPT_CONTEXT = "mirrorline/sms/receipt/1"
private const val SMS_HISTORY_VERSION = 3
private const val RETENTION_KEY = "retention"
private const val PRIVACY_KEY = "privacy"

// Keep migrations, settings, and receipt operations within the owning database.
@Suppress("TooManyFunctions")
internal class AndroidSmsInbox(
    context: Context,
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-sms-history"),
    databaseName: String = "sms-history.db",
    private val now: () -> Instant = Clock.System::now,
) : SQLiteOpenHelper(context, databaseName, null, SMS_HISTORY_VERSION) {
    private val preferences = context.getSharedPreferences("$databaseName-settings", Context.MODE_PRIVATE)
    private val contacts = AndroidSmsContactNames(context)
    private val cards = ContactCards(protection, "sms_contact", "mirrorline/sms/contact/1")

    fun retention(): SmsHistoryRetention =
        SmsHistoryRetention.entries.firstOrNull { it.name == preferences.getString(RETENTION_KEY, null) }
            ?: SmsHistoryRetention.Default

    fun privacy(): SmsPrivacy {
        val value = preferences.getString(PRIVACY_KEY, null)
        return SmsPrivacy.entries.firstOrNull { it.name == value } ?: SmsPrivacy.Default
    }

    fun setRetention(value: SmsHistoryRetention) {
        if (!preferences.edit().putString(RETENTION_KEY, value.name).commit()) {
            throw PairingStorageException(IOException("Could not save SMS history retention."))
        }
    }

    fun setPrivacy(value: SmsPrivacy) {
        if (!preferences.edit().putString(PRIVACY_KEY, value.name).commit()) {
            throw PairingStorageException(IOException("Could not save SMS privacy."))
        }
    }

    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL(
            """
            CREATE TABLE sms_receipt (
                scope TEXT NOT NULL, message_id TEXT NOT NULL, fingerprint TEXT NOT NULL, protected_event TEXT NOT NULL,
                is_read INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY (scope, message_id)
            )
            """.trimIndent(),
        )
        ContactCards.createTable(database, "sms_contact")
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(oldVersion in 1..2 && newVersion == SMS_HISTORY_VERSION) {
            "Missing SMS history database migration from $oldVersion to $newVersion."
        }
        if (oldVersion == 1) {
            database.execSQL("ALTER TABLE sms_receipt ADD COLUMN is_read INTEGER NOT NULL DEFAULT 0")
        }
        ContactCards.createTable(database, "sms_contact")
    }

    fun commit(
        scope: String,
        messageId: String,
        fingerprint: String,
        event: SmsEvent,
    ): Boolean = commitReceipt(scope, messageId, fingerprint, event) != SmsReceiptCommit.Conflict

    fun commitReceipt(
        scope: String,
        messageId: String,
        fingerprint: String,
        event: SmsEvent,
    ): SmsReceiptCommit {
        val expired = retention().expires(event.occurredAt, now())
        val values =
            ContentValues().apply {
                put("scope", scope)
                put("message_id", messageId)
                put("fingerprint", fingerprint)
                val context = smsReceiptContext(scope, messageId, fingerprint)
                // The contact card is kept once per number, not in every receipt.
                val stored = SmsEventJson.encode(event.copy(contact = null))
                put("protected_event", if (expired) "" else protection.encrypt(stored, context))
            }
        return writableDatabase.transaction {
            val inserted = insertWithOnConflict("sms_receipt", null, values, SQLiteDatabase.CONFLICT_IGNORE) != -1L
            val identity = arrayOf(scope, messageId, fingerprint)
            if (expired) expireReceipt(identity)
            if (inserted && !expired) cards.save(this, scope, event.peerAddress, event.occurredAt, event.contact)
            receiptOutcome(inserted, expired, identity)
        }
    }

    /** The Source's saved name and photo for [address], from the latest event that carried one. */
    fun contactFor(
        scope: SmsHistoryScope,
        address: String,
    ): ContactCard? {
        contactLoads++
        return cards.find(readableDatabase, scope.storageKey, address)
    }

    /** How many cards were read from storage; lets tests check that a page loads each number once. */
    internal var contactLoads = 0
        private set

    /** Removes every received contact card of one link, for example when that link or account is removed. */
    fun deleteContacts(scope: SmsHistoryScope) = cards.deleteScope(writableDatabase, scope.storageKey)

    fun page(
        scopes: List<SmsHistoryScope>,
        query: String = "",
    ): SmsHistoryPage {
        val policy = retention()
        val privacy = privacy()
        val checkedAt = now()
        val history = scopes.distinct().flatMap { history(it, policy, checkedAt) }
        if (privacy == SmsPrivacy.NewSmsOnly) {
            return SmsHistoryPage(emptyList(), policy, privacy, history.count { it.isUnread })
        }
        val addresses = history.asSequence().mapNotNull { it.event.peerAddress }
        val matches = contacts.matchingAddresses(addresses, query.trim())
        return SmsHistoryPage(smsConversations(history, query, matches, privacy), policy, privacy)
    }

    fun records(scopes: List<SmsHistoryScope>): SmsRecordPage {
        val policy = retention()
        val privacy = privacy()
        val checkedAt = now()
        val entries = scopes.distinct().flatMap { scope -> history(scope, policy, checkedAt).map { scope to it } }
        val newSmsCount = entries.count { (_, entry) -> entry.isUnread }
        if (privacy == SmsPrivacy.NewSmsOnly) return SmsRecordPage.CountOnly(policy, newSmsCount)
        // One lookup and decryption per distinct number on the page, not one per message.
        val loaded = mutableMapOf<Pair<SmsHistoryScope, String>, ContactCard?>()

        fun cardOf(
            scope: SmsHistoryScope,
            address: String,
        ): ContactCard? =
            if ((scope to address) in
                loaded
            ) {
                loaded[scope to address]
            } else {
                contactFor(scope, address).also { loaded[scope to address] = it }
            }
        val records =
            entries
                .map { (scope, entry) ->
                    val card =
                        entry.event.peerAddress?.let { cardOf(scope, it) }
                    entry.toRecord(scope, privacy, card)
                }.sortedWith(RECORD_ORDER)
        return SmsRecordPage.Records(policy, newSmsCount, privacy, records)
    }

    fun markRead(
        scopes: List<SmsHistoryScope>,
        conversation: SmsConversation,
    ) {
        writableDatabase.transaction {
            for (scope in scopes.distinct().filter { it.sourceId == conversation.sourceId }) {
                for (id in conversation.unreadMessageIds) {
                    execSQL(
                        """
                        UPDATE sms_receipt SET is_read = 1
                        WHERE scope = ? AND message_id = ? AND protected_event <> ''
                        """.trimIndent(),
                        arrayOf(scope.storageKey, id),
                    )
                }
            }
        }
    }

    fun receipt(
        scope: SmsHistoryScope,
        messageId: String,
    ): SmsHistoryEntry? = history(scope, retention(), now(), messageId).singleOrNull()

    fun applyReadState(
        scope: SmsHistoryScope,
        state: SmsReadState,
    ): Boolean {
        if (state.challengeId != scope.challengeId || state.sourceId != scope.sourceId) return false
        val read = ContentValues().apply { put("is_read", 1) }
        return writableDatabase.update(
            "sms_receipt",
            read,
            "scope = ? AND message_id = ? AND protected_event <> ''",
            arrayOf(scope.storageKey, state.sourceMessageId),
        ) == 1
    }

    private fun history(
        scope: SmsHistoryScope,
        policy: SmsHistoryRetention,
        now: Instant,
        messageId: String? = null,
    ): List<SmsHistoryEntry> {
        val storage = scope.storageKey
        val messageFilter = if (messageId == null) "" else "AND message_id = ?"
        val arguments = if (messageId == null) arrayOf(storage) else arrayOf(storage, messageId)
        return writableDatabase.transaction {
            val expired = mutableListOf<Array<String>>()
            val history =
                rawQuery(
                    """
                    SELECT message_id, fingerprint, protected_event, is_read
                    FROM sms_receipt WHERE scope = ? AND protected_event <> '' $messageFilter
                    """.trimIndent(),
                    arguments,
                ).use { rows ->
                    buildList {
                        while (rows.moveToNext()) {
                            val id = rows.getString(0)
                            val fingerprint = rows.getString(1)
                            val event = decodeProtectedEvent(storage, id, fingerprint, rows.getString(2))
                            if (policy.expires(event.occurredAt, now)) {
                                expired.add(arrayOf(storage, id, fingerprint))
                            } else {
                                val isRead = rows.getInt(rows.getColumnIndexOrThrow("is_read")) != 0
                                add(SmsHistoryEntry(scope.sourceId, id, event, isRead))
                            }
                        }
                    }
                }
            expireAndSweep(storage, messageId, expired, history)
            history
        }
    }

    private fun SQLiteDatabase.expireAndSweep(
        scope: String,
        messageId: String?,
        expired: List<Array<String>>,
        live: List<SmsHistoryEntry>,
    ) {
        expired.forEach { expireReceipt(it) }
        if (messageId == null) cards.dropOrphans(this, scope, live.mapNotNull { it.event.peerAddress }.toSet())
    }

    // Malformed ciphertext and undecodable plaintext fail here as PairingStorageException. Authentication
    // failures (GeneralSecurityException) are not converted here; AndroidDeliveryEvents.onDeliveryStorage wraps them.
    private fun decodeProtectedEvent(
        storage: String,
        messageId: String,
        fingerprint: String,
        protectedEvent: String,
    ): SmsEvent {
        val context = smsReceiptContext(storage, messageId, fingerprint)
        val plaintext =
            try {
                protection.decrypt(protectedEvent, context)
            } catch (cause: IllegalArgumentException) {
                throw PairingStorageException(cause)
            }
        return SmsEventJson.decodeStored(plaintext)
            ?: throw PairingStorageException(IllegalStateException("Invalid protected SMS receipt."))
    }
}

private const val RECEIPT_IDENTITY = "scope = ? AND message_id = ? AND fingerprint = ?"

// Newest first; equal timestamps stay stable by link scope and message ID.
private val RECORD_ORDER: Comparator<SmsRecord> =
    compareByDescending<SmsRecord> { it.occurredAt }
        .thenBy { it.scope.storageKey }
        .thenBy { it.messageId }

private fun SmsHistoryEntry.toRecord(
    scope: SmsHistoryScope,
    privacy: SmsPrivacy,
    sourceContact: ContactCard?,
): SmsRecord =
    SmsRecord(
        scope = scope,
        messageId = messageId,
        sim = event.sim,
        direction = event.direction,
        peerAddress = event.peerAddress,
        occurredAt = event.occurredAt,
        isUnread = isUnread,
        body = event.body.takeIf { privacy == SmsPrivacy.SenderAndContent },
        sourceContact = sourceContact,
    )

private fun SQLiteDatabase.expireReceipt(identity: Array<String>) {
    // The payload is removed; the authenticated envelope fingerprint still prevents replay.
    execSQL("UPDATE sms_receipt SET protected_event = '' WHERE $RECEIPT_IDENTITY AND protected_event <> ''", identity)
}

internal val SmsHistoryScope.storageKey: String
    get() = "${local.accountId}:${local.deviceId}:${local.generation}:$challengeId:$sourceId"

internal enum class SmsReceiptCommit { New, Known, Conflict }

private fun SQLiteDatabase.receiptOutcome(
    inserted: Boolean,
    expired: Boolean,
    identity: Array<String>,
): SmsReceiptCommit =
    when {
        inserted && !expired -> SmsReceiptCommit.New
        inserted || hasReceipt(identity) -> SmsReceiptCommit.Known
        else -> SmsReceiptCommit.Conflict
    }

private fun SQLiteDatabase.hasReceipt(identity: Array<String>): Boolean =
    DatabaseUtils.longForQuery(this, "SELECT count(*) FROM sms_receipt WHERE $RECEIPT_IDENTITY", identity) == 1L

internal fun smsReceiptContext(
    scope: String,
    messageId: String,
    fingerprint: String,
): ByteArray = JSONArray(listOf(RECEIPT_CONTEXT, scope, messageId, fingerprint)).toString().encodeToByteArray()
