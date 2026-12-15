package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.SmsSlotConsent
import org.json.JSONArray
import java.util.UUID

internal data class SmsGrantScope(
    val challenge: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
)

internal data class PendingSms(
    val id: String,
    val slot: Int,
    val activation: String,
    val expiresAtMillis: Long,
    val protectedEvent: String,
    val envelope: String?,
)

// Slot grants and encrypted pending messages share the same transaction boundary.
@Suppress("TooManyFunctions")
internal class AndroidSmsOutbox(
    context: Context,
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-sms-outbox"),
    databaseName: String = "sms-outbox.db",
) : SQLiteOpenHelper(context, databaseName, null, SMS_OUTBOX_VERSION) {
    override fun onCreate(database: SQLiteDatabase) {
        database.createSmsActionGrants()
        database.createSmsReplyOrigins()
        database.execSQL(
            """
            CREATE TABLE sms_slot (
                slot INTEGER PRIMARY KEY, subscription INTEGER NOT NULL, card INTEGER NOT NULL, activation TEXT NOT NULL
            )
            """.trimIndent(),
        )
        database.execSQL(
            """
            CREATE TABLE sms_grant (
                challenge TEXT NOT NULL, slot INTEGER NOT NULL, consent_revision INTEGER NOT NULL,
                lifecycle_revision INTEGER NOT NULL, PRIMARY KEY (challenge, slot)
            )
            """.trimIndent(),
        )
        database.execSQL(
            """
            CREATE TABLE sms_pending (
                challenge TEXT NOT NULL, message_id TEXT NOT NULL, slot INTEGER NOT NULL, activation TEXT NOT NULL,
                consent_revision INTEGER NOT NULL, lifecycle_revision INTEGER NOT NULL, expires INTEGER NOT NULL,
                protected_event TEXT, envelope TEXT, PRIMARY KEY (challenge, message_id)
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(oldVersion in 1 until SMS_OUTBOX_VERSION && newVersion == SMS_OUTBOX_VERSION) {
            "Missing SMS outbox migration from $oldVersion to $newVersion."
        }
        if (oldVersion == 1) database.createSmsActionGrants()
        database.createSmsReplyOrigins()
    }

    fun activate(line: AndroidSmsLine): SmsSim =
        writableDatabase.transaction {
            val found =
                query(
                    "sms_slot",
                    arrayOf("activation"),
                    "slot = ? AND subscription = ? AND card = ?",
                    arrayOf(line.slot.toString(), line.subscriptionId.toString(), line.cardId.toString()),
                    null,
                    null,
                    null,
                ).use { if (it.moveToFirst()) it.getString(0) else null }
            val activation =
                found ?: UUID.randomUUID().toString().also {
                    val values =
                        ContentValues().apply {
                            put("slot", line.slot)
                            put("subscription", line.subscriptionId)
                            put("card", line.cardId)
                            put("activation", it)
                        }
                    replaceOrThrow("sms_slot", null, values)
                    delete("sms_reply_origin", "slot = ?", arrayOf(line.slot.toString()))
                }
            SmsSim(line.slot, activation)
        }

    fun grant(
        scope: SmsGrantScope,
        slot: Int,
    ) {
        val values =
            ContentValues().apply {
                put("challenge", scope.challenge)
                put("slot", slot)
                put("consent_revision", scope.consentRevision)
                put("lifecycle_revision", scope.lifecycleRevision)
            }
        writableDatabase.replaceOrThrow("sms_grant", null, values)
    }

    fun enabled(
        scope: SmsGrantScope,
        slot: Int,
    ): Boolean = readableDatabase.grantRevision(scope.challenge, slot, scope.lifecycleRevision) == scope.consentRevision

    fun setActionGrant(
        scope: SmsGrantScope,
        slot: Int,
        permission: SmsPermission,
        enabled: Boolean,
    ) {
        require(permission != SmsPermission.View && slot >= 0)
        if (enabled) {
            val values =
                ContentValues().apply {
                    put("challenge", scope.challenge)
                    put("slot", slot)
                    put("permission", permission.name)
                    put("consent_revision", scope.consentRevision)
                    put("lifecycle_revision", scope.lifecycleRevision)
                }
            writableDatabase.replaceOrThrow("sms_action_grant", null, values)
        } else {
            writableDatabase.delete(
                "sms_action_grant",
                "challenge = ? AND slot = ? AND permission = ?",
                arrayOf(scope.challenge, slot.toString(), permission.name),
            )
        }
    }

    fun actionConsent(
        scope: SmsGrantScope,
        slot: Int,
    ): SmsSlotConsent =
        readableDatabase
            .rawQuery(
                """
                SELECT permission FROM sms_action_grant
                WHERE challenge = ? AND slot = ? AND consent_revision = ? AND lifecycle_revision = ?
                """.trimIndent(),
                arrayOf(
                    scope.challenge,
                    slot.toString(),
                    scope.consentRevision.toString(),
                    scope.lifecycleRevision.toString(),
                ),
            ).use { rows ->
                val grants =
                    buildSet {
                        while (rows.moveToNext()) add(SmsPermission.valueOf(rows.getString(0)))
                    }
                SmsSlotConsent(slot, grants)
            }

    fun revoke(
        challenge: String,
        slot: Int? = null,
    ) {
        val filter = if (slot == null) "challenge = ?" else "challenge = ? AND slot = ?"
        val args = if (slot == null) arrayOf(challenge) else arrayOf(challenge, slot.toString())
        writableDatabase.transaction {
            delete("sms_grant", filter, args)
            update("sms_pending", clearedPayload(), filter, args)
        }
    }

    fun clear() {
        writableDatabase.transaction {
            delete("sms_grant", null, null)
            delete("sms_action_grant", null, null)
            delete("sms_pending", null, null)
            delete("sms_reply_origin", null, null)
            delete("sms_slot", null, null)
            protection.clear()
        }
    }

    fun capture(
        challenge: String,
        lifecycleRevision: Long,
        id: String,
        event: SmsEvent,
        expiresAtMillis: Long,
    ): Boolean =
        writableDatabase.transaction {
            delete("sms_pending", "expires <= ?", arrayOf(System.currentTimeMillis().toString()))
            val revision = grantRevision(challenge, event.sim.slot, lifecycleRevision)
            val active = isActive(event.sim)
            if (revision != null && active) {
                val scope = SmsGrantScope(challenge, revision, lifecycleRevision)
                val values = captureValues(scope, id, event, expiresAtMillis)
                insertWithOnConflict("sms_pending", null, values, SQLiteDatabase.CONFLICT_IGNORE) != -1L
            } else {
                false
            }
        }

    fun pending(
        scope: SmsGrantScope,
        nowMillis: Long,
    ): List<PendingSms> =
        writableDatabase.transaction {
            delete("sms_pending", "expires <= ?", arrayOf(nowMillis.toString()))
            rawQuery(
                """
                SELECT message_id, slot, activation, expires, protected_event, envelope
                FROM sms_pending WHERE challenge = ? AND consent_revision = ? AND lifecycle_revision = ?
                  AND protected_event IS NOT NULL ORDER BY rowid LIMIT 32
                """.trimIndent(),
                arrayOf(scope.challenge, scope.consentRevision.toString(), scope.lifecycleRevision.toString()),
            ).use {
                buildList {
                    while (it.moveToNext()) {
                        add(it.pendingSms())
                    }
                }
            }
        }

    fun canUpload(
        scope: SmsGrantScope,
        item: PendingSms,
        current: SmsSim,
        nowMillis: Long,
    ): Boolean =
        current == SmsSim(item.slot, item.activation) &&
            item.expiresAtMillis > nowMillis &&
            enabled(scope, item.slot)

    fun payload(
        challenge: String,
        item: PendingSms,
    ): ByteArray = protection.decrypt(item.protectedEvent, captureContext(challenge, item.id))

    fun rememberReplyOrigin(
        scope: SmsGrantScope,
        id: String,
        event: SmsEvent,
    ) {
        val address = event.peerAddress?.takeIf { event.direction == SmsDirection.Incoming } ?: return
        writableDatabase.transaction {
            val sim = event.sim
            val granted = grantRevision(scope.challenge, sim.slot, scope.lifecycleRevision) == scope.consentRevision
            if (!granted || !isActive(sim)) return@transaction
            val context = originContext(scope.challenge, id, sim)
            val protectedAddress = protection.encrypt(address.encodeToByteArray(), context)
            val values =
                ContentValues().apply {
                    put("challenge", scope.challenge)
                    put("message_id", id)
                    put("slot", sim.slot)
                    put("activation", sim.activationId)
                    put("address", protectedAddress)
                }
            insertWithOnConflict("sms_reply_origin", null, values, SQLiteDatabase.CONFLICT_IGNORE)
        }
    }

    fun replyOrigin(
        scope: SmsActionScope,
        id: String,
    ): SmsConversationKey? =
        readableDatabase
            .rawQuery(
                "SELECT slot, activation, address FROM sms_reply_origin WHERE challenge = ? AND message_id = ?",
                arrayOf(scope.challengeId, id),
            ).use { row ->
                if (!row.moveToFirst()) return@use null
                val sim = SmsSim(row.getInt(0), row.getString(1))
                val address = protection.decrypt(row.getString(2), originContext(scope.challengeId, id, sim))
                SmsConversationKey(scope.sourceId, sim, address.decodeToString())
            }

    fun seal(
        challenge: String,
        item: PendingSms,
        envelope: String,
    ): Boolean {
        val values = ContentValues().apply { put("envelope", envelope) }
        return writableDatabase.update(
            "sms_pending",
            values,
            "challenge = ? AND message_id = ? AND protected_event = ? AND envelope IS NULL",
            arrayOf(challenge, item.id, item.protectedEvent),
        ) == 1
    }

    fun uploaded(
        challenge: String,
        messageId: String,
    ) {
        writableDatabase.update(
            "sms_pending",
            clearedPayload(),
            "challenge = ? AND message_id = ?",
            arrayOf(challenge, messageId),
        )
    }

    private fun captureValues(
        scope: SmsGrantScope,
        id: String,
        event: SmsEvent,
        expiresAtMillis: Long,
    ): ContentValues =
        ContentValues().apply {
            put("challenge", scope.challenge)
            put("message_id", id)
            put("slot", event.sim.slot)
            put("activation", event.sim.activationId)
            put("consent_revision", scope.consentRevision)
            put("lifecycle_revision", scope.lifecycleRevision)
            put("expires", expiresAtMillis)
            put("protected_event", protection.encrypt(SmsEventJson.encode(event), captureContext(scope.challenge, id)))
        }
}

private const val SMS_OUTBOX_VERSION = 3

private fun SQLiteDatabase.grantRevision(
    challenge: String,
    slot: Int,
    lifecycle: Long,
): Long? =
    query(
        "sms_grant",
        arrayOf("consent_revision"),
        "challenge = ? AND slot = ? AND lifecycle_revision = ?",
        arrayOf(challenge, slot.toString(), lifecycle.toString()),
        null,
        null,
        null,
    ).use { if (it.moveToFirst()) it.getLong(0) else null }

private fun SQLiteDatabase.isActive(sim: SmsSim): Boolean =
    DatabaseUtils.longForQuery(
        this,
        "SELECT count(*) FROM sms_slot WHERE slot = ? AND activation = ?",
        arrayOf(sim.slot.toString(), sim.activationId),
    ) == 1L

private fun captureContext(
    challenge: String,
    id: String,
): ByteArray = JSONArray(listOf("mirrorline/sms/capture/1", challenge, id)).toString().encodeToByteArray()

private fun originContext(
    challenge: String,
    id: String,
    sim: SmsSim,
): ByteArray =
    JSONArray(listOf("mirrorline/sms/reply-origin/1", challenge, id, sim.slot, sim.activationId))
        .toString()
        .encodeToByteArray()

private fun SQLiteDatabase.createSmsReplyOrigins() {
    execSQL(
        """
        CREATE TABLE sms_reply_origin (
            challenge TEXT NOT NULL, message_id TEXT NOT NULL, slot INTEGER NOT NULL,
            activation TEXT NOT NULL, address TEXT NOT NULL, PRIMARY KEY (challenge, message_id)
        )
        """.trimIndent(),
    )
}

private fun SQLiteDatabase.createSmsActionGrants() {
    execSQL(
        """
        CREATE TABLE sms_action_grant (
            challenge TEXT NOT NULL, slot INTEGER NOT NULL, permission TEXT NOT NULL,
            consent_revision INTEGER NOT NULL, lifecycle_revision INTEGER NOT NULL,
            PRIMARY KEY (challenge, slot, permission)
        )
        """.trimIndent(),
    )
}

private fun Cursor.pendingSms(): PendingSms =
    PendingSms(
        getString(getColumnIndexOrThrow("message_id")),
        getInt(getColumnIndexOrThrow("slot")),
        getString(getColumnIndexOrThrow("activation")),
        getLong(getColumnIndexOrThrow("expires")),
        getString(getColumnIndexOrThrow("protected_event")),
        getString(getColumnIndexOrThrow("envelope")),
    )

private fun clearedPayload(): ContentValues =
    ContentValues().apply {
        putNull("protected_event")
        putNull("envelope")
    }

private inline fun <T> SQLiteDatabase.transaction(block: SQLiteDatabase.() -> T): T {
    beginTransaction()
    try {
        return block().also { setTransactionSuccessful() }
    } finally {
        endTransaction()
    }
}
