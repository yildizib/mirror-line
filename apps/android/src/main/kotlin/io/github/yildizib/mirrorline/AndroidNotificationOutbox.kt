package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import org.json.JSONArray
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Instant

internal data class NotificationCapture(
    val scope: NotificationGrantScope,
    val sourceId: String,
    val app: NotificationApp,
    val platformKeyHash: String,
    val grantActivation: String,
    val expires: Instant,
    val linkExpires: Instant,
) {
    val key: String get() = "${scope.key}:$grantActivation:$platformKeyHash"
}

internal data class PendingNotification(
    val id: String,
    val grantActivation: String,
    val expires: Instant,
    val event: MirroredNotification,
    val envelope: String?,
)

internal class AndroidNotificationOutbox(
    context: Context,
) : SQLiteOpenHelper(context, "notification-outbox.db", null, 2) {
    private val protection = AndroidKeystoreBox("mirrorline-notification-outbox")

    override fun onCreate(database: SQLiteDatabase) {
        val active =
            "CREATE TABLE active_notification (key TEXT PRIMARY KEY, payload TEXT NOT NULL, expires INTEGER NOT NULL)"
        database.execSQL(active)
        database.execSQL(
            """
            CREATE TABLE pending_notification (
                id TEXT PRIMARY KEY, scope TEXT NOT NULL, grant_activation TEXT NOT NULL,
                expires INTEGER NOT NULL, payload TEXT NOT NULL, envelope TEXT
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(oldVersion == 1 && newVersion == 2)
        database.execSQL("ALTER TABLE active_notification ADD COLUMN expires INTEGER NOT NULL DEFAULT 0")
        // Legacy snapshots have no verifiable expiry. Preserve their pending events.
        database.delete("active_notification", null, null)
    }

    fun post(
        capture: NotificationCapture,
        authorized: () -> Boolean,
        content: (NotificationId) -> NotificationContent,
    ) {
        writableDatabase.transaction {
            if (!authorized()) return@transaction
            val now = Clock.System.now()
            pruneNotifications(now)
            val previous = active(capture.key, protection)
            val id = previous?.notification ?: NotificationId(capture.sourceId, capture.app, newNotificationId())
            val snapshot = content(id)
            if (previous?.content != snapshot) {
                val revision = previous?.let { it.revision + 1 } ?: 0
                val event = MirroredNotification(id, revision, now, snapshot)
                queue(capture, event)
                val payload = protection.sealNotification("active", capture.key, event)
                val values = arrayOf<Any>(capture.key, payload, capture.linkExpires.toEpochMilliseconds())
                execSQL("INSERT OR REPLACE INTO active_notification VALUES (?, ?, ?)", values)
                trimNotificationRows("active_notification", "key", ACTIVE_LIMIT)
            }
        }
    }

    fun remove(
        capture: NotificationCapture,
        authorized: () -> Boolean,
    ) {
        writableDatabase.transaction {
            if (!authorized()) return@transaction
            val now = Clock.System.now()
            pruneNotifications(now)
            val previous = active(capture.key, protection) ?: return@transaction
            val removed = previous.copy(revision = previous.revision + 1, content = null, observedAt = now)
            queue(capture, removed)
            delete("active_notification", "key = ?", arrayOf(capture.key))
        }
    }

    fun pending(
        scope: NotificationGrantScope,
        now: Instant,
    ): List<PendingNotification> =
        writableDatabase.transaction {
            pruneNotifications(now)
            val query =
                """
                SELECT id, grant_activation, expires, payload, envelope FROM pending_notification
                WHERE scope = ? ORDER BY rowid LIMIT 32
                """.trimIndent()
            rawQuery(query, arrayOf(scope.key)).use { rows ->
                buildList {
                    while (rows.moveToNext()) {
                        val id = rows.getString(0)
                        val expires = Instant.fromEpochMilliseconds(rows.getLong(2))
                        val event = protection.openNotification("pending", id, rows.getString(PAYLOAD_COLUMN))
                        add(PendingNotification(id, rows.getString(1), expires, event, rows.getString(ENVELOPE_COLUMN)))
                    }
                }
            }
        }

    fun saveEnvelope(
        id: String,
        envelope: String,
    ): Boolean {
        val values = ContentValues().apply { put("envelope", envelope) }
        return writableDatabase.update("pending_notification", values, "id = ? AND envelope IS NULL", arrayOf(id)) == 1
    }

    fun drop(id: String) {
        writableDatabase.delete("pending_notification", "id = ?", arrayOf(id))
    }

    fun clear() {
        writableDatabase.transaction {
            delete("active_notification", null, null)
            delete("pending_notification", null, null)
        }
    }

    fun revoke(
        scope: NotificationGrantScope,
        activation: String,
    ) {
        writableDatabase.transaction {
            delete("active_notification", "key LIKE ?", arrayOf("${scope.key}:$activation:%"))
            delete("pending_notification", "scope = ? AND grant_activation = ?", arrayOf(scope.key, activation))
        }
    }

    fun activeReplySnapshot(
        scope: NotificationGrantScope,
        activation: String,
        platformKeyHash: String,
    ): MirroredNotification? = readableDatabase.active("${scope.key}:$activation:$platformKeyHash", protection)

    private fun SQLiteDatabase.queue(
        capture: NotificationCapture,
        event: MirroredNotification,
    ) {
        val id = newNotificationId()
        val payload = protection.sealNotification("pending", id, event)
        val expires = capture.expires.toEpochMilliseconds()
        val values = arrayOf<Any>(id, capture.scope.key, capture.grantActivation, expires, payload)
        execSQL("INSERT INTO pending_notification VALUES (?, ?, ?, ?, ?, NULL)", values)
        trimNotificationRows("pending_notification", "id", PENDING_LIMIT)
    }
}

private fun SQLiteDatabase.active(
    key: String,
    protection: AndroidKeystoreBox,
): MirroredNotification? =
    rawQuery("SELECT payload FROM active_notification WHERE key = ?", arrayOf(key)).use { rows ->
        if (rows.moveToFirst()) protection.openNotification("active", key, rows.getString(0)) else null
    }

private fun SQLiteDatabase.pruneNotifications(now: Instant) {
    val expires = arrayOf(now.toEpochMilliseconds().toString())
    delete("active_notification", "expires <= ?", expires)
    delete("pending_notification", "expires <= ?", expires)
}

private fun SQLiteDatabase.trimNotificationRows(
    table: String,
    key: String,
    limit: Int,
) {
    execSQL("DELETE FROM $table WHERE $key IN (SELECT $key FROM $table ORDER BY rowid DESC LIMIT -1 OFFSET $limit)")
}

private fun AndroidKeystoreBox.sealNotification(
    bucket: String,
    id: String,
    event: MirroredNotification,
): String = encrypt(NotificationEventJson.encode(event), notificationContext(bucket, id))

private fun AndroidKeystoreBox.openNotification(
    bucket: String,
    id: String,
    payload: String,
): MirroredNotification {
    val bytes = decrypt(payload, notificationContext(bucket, id))
    return checkNotNull(NotificationEventJson.decode(bytes))
}

private fun notificationContext(
    bucket: String,
    id: String,
): ByteArray = JSONArray(listOf("mirrorline/notification-outbox/1", bucket, id)).toString().encodeToByteArray()

private fun newNotificationId(): String = UUID.randomUUID().toString()

private const val PAYLOAD_COLUMN = 3
private const val ENVELOPE_COLUMN = 4
private const val ACTIVE_LIMIT = 256
private const val PENDING_LIMIT = 512
