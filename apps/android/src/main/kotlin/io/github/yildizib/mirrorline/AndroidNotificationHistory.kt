package io.github.yildizib.mirrorline

import android.content.Context
import android.content.SharedPreferences
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.NotificationPreferences
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationHistoryItem
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationPrivacy
import io.github.yildizib.mirrorline.notifications.domain.NotificationRetention
import org.json.JSONArray
import java.io.IOException
import java.security.MessageDigest
import kotlin.time.Clock
import kotlin.time.Instant

/** History and receipt are committed atomically; receipts remain independent of presentation retention. */
internal class AndroidNotificationHistory(
    context: Context,
    name: String = "mirrored-notifications.db",
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-notification-history"),
) : SQLiteOpenHelper(context, name, null, 2) {
    private val settings = context.getSharedPreferences("$name.settings", Context.MODE_PRIVATE)

    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL(
            """
            CREATE TABLE notification_event (
                scope TEXT NOT NULL, instance TEXT NOT NULL, revision INTEGER NOT NULL, payload TEXT NOT NULL,
                observed_at INTEGER NOT NULL, terminal INTEGER NOT NULL,
                PRIMARY KEY (scope, instance, revision)
            )
            """.trimIndent(),
        )
        database.execSQL(
            "CREATE TABLE notification_receipt (scope TEXT, id TEXT, fingerprint TEXT, PRIMARY KEY (scope, id))",
        )
        database.createNotificationDismissal()
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(oldVersion == 1 && newVersion == 2)
        database.execSQL("ALTER TABLE notification_event ADD COLUMN observed_at INTEGER NOT NULL DEFAULT 0")
        database.execSQL("ALTER TABLE notification_event ADD COLUMN terminal INTEGER NOT NULL DEFAULT 0")
        val query = "SELECT rowid, scope, instance, revision, payload FROM notification_event"
        database.rawQuery(query, null).use { rows ->
            while (rows.moveToNext()) {
                val scope = rows.getString(1)
                val event = protection.openEvent(scope, rows.getString(2), rows.getLong(3), rows.getString(4))
                val values = arrayOf<Any>(event.observedAt.toEpochMilliseconds(), event.terminal, rows.getLong(0))
                database.execSQL("UPDATE notification_event SET observed_at = ?, terminal = ? WHERE rowid = ?", values)
            }
        }
        database.createNotificationDismissal()
    }

    fun preferences(): NotificationPreferences =
        NotificationPreferences(
            privacy = settings.enumSetting("privacy", NotificationPrivacy.Default),
            retention = settings.enumSetting("retention", NotificationRetention.Default),
        )

    fun setPreferences(preferences: NotificationPreferences) {
        val editor =
            settings
                .edit()
                .putString("privacy", preferences.privacy.name)
                .putString("retention", preferences.retention.name)
        if (!editor.commit()) throw PairingStorageException(IOException("Could not save notification settings."))
        writableDatabase.transaction { retainNotifications(preferences, Clock.System.now()) }
    }

    fun history(scopes: List<NotificationHistoryScope>): NotificationHistoryPage =
        writableDatabase.transaction {
            val preferences = preferences()
            retainNotifications(preferences, Clock.System.now())
            val items = scopes.flatMap { entries(it.storageKey) }
            NotificationHistoryPage(items, preferences)
        }

    fun dismiss(
        scope: String,
        id: NotificationId,
        revision: Long,
    ): Boolean =
        writableDatabase.transaction {
            val key = id.storageKey
            val event = latest(scope, key)
            if (event?.revision != revision || event.content == null) return@transaction false
            execSQL("INSERT OR IGNORE INTO notification_dismissal VALUES (?, ?)", arrayOf(scope, key))
            true
        }

    fun dismissed(
        scope: String,
        id: NotificationId,
    ): Boolean =
        readableDatabase
            .rawQuery(
                "SELECT 1 FROM notification_dismissal WHERE scope = ? AND instance = ?",
                arrayOf(scope, id.storageKey),
            ).use { it.moveToFirst() }

    fun applyEvent(
        scope: String,
        receipt: String,
        fingerprint: String,
        event: MirroredNotification,
    ): NotificationCommit =
        writableDatabase.transaction {
            val query = "SELECT fingerprint FROM notification_receipt WHERE scope = ? AND id = ?"
            val known =
                rawQuery(query, arrayOf(scope, receipt)).use { if (it.moveToFirst()) it.requireFingerprint() else null }
            if (known != null) {
                return@transaction if (known == fingerprint) NotificationCommit.Known else NotificationCommit.Conflict
            }
            val recorded = record(scope, event)
            if (recorded != NotificationCommit.Conflict) {
                execSQL("INSERT INTO notification_receipt VALUES (?, ?, ?)", arrayOf(scope, receipt, fingerprint))
                retainNotifications(preferences(), Clock.System.now())
            }
            recorded
        }

    private fun SQLiteDatabase.record(
        scope: String,
        event: MirroredNotification,
    ): NotificationCommit {
        val key = event.notification.storageKey
        val previous = latest(scope, key)
        if (previous?.revision == event.revision && previous != event) return NotificationCommit.Conflict
        return if (previous == null || event.advances(previous)) {
            val aad = eventContext(scope, key, event.revision)
            val payload = protection.encrypt(NotificationEventJson.encode(event), aad)
            val observed = event.observedAt.toEpochMilliseconds()
            val values = arrayOf<Any>(scope, key, event.revision, payload, observed, event.terminal)
            execSQL("INSERT INTO notification_event VALUES (?, ?, ?, ?, ?, ?)", values)
            NotificationCommit.Applied
        } else {
            NotificationCommit.Known
        }
    }

    private fun SQLiteDatabase.latest(
        scope: String,
        key: String,
    ): MirroredNotification? {
        val query =
            """
            SELECT revision, payload FROM notification_event
            WHERE scope = ? AND instance = ? ORDER BY revision DESC LIMIT 1
            """.trimIndent()
        return rawQuery(query, arrayOf(scope, key)).use { rows ->
            if (rows.moveToFirst()) protection.openEvent(scope, key, rows.getLong(0), rows.getString(1)) else null
        }
    }

    private fun SQLiteDatabase.entries(scope: String): List<NotificationHistoryItem> =
        rawQuery(notificationHistoryQuery, arrayOf(scope)).use { rows ->
            buildList {
                while (rows.moveToNext()) {
                    val event = protection.openEvent(scope, rows.getString(0), rows.getLong(1), rows.getString(2))
                    val active = rows.getInt(TERMINAL_COLUMN) == 0
                    val dismissed = rows.getInt(DISMISSED_COLUMN) != 0
                    add(NotificationHistoryItem(event, active, dismissed))
                }
            }
        }
}

internal enum class NotificationCommit { Applied, Known, Conflict }

private fun AndroidKeystoreBox.openEvent(
    scope: String,
    key: String,
    revision: Long,
    payload: String,
): MirroredNotification {
    val plaintext =
        try {
            decrypt(payload, eventContext(scope, key, revision))
        } catch (cause: IllegalArgumentException) {
            throw PairingStorageException(cause)
        }
    return NotificationEventJson.decode(plaintext)
        ?: throw PairingStorageException(IllegalStateException("Stored notification row cannot be decoded."))
}

private inline fun <reified T : Enum<T>> SharedPreferences.enumSetting(
    key: String,
    default: T,
): T {
    val stored = getString(key, null)
    return enumValues<T>().firstOrNull { it.name == stored } ?: default
}

internal val NotificationHistoryScope.storageKey: String
    get() = SmsHistoryScope(local, challengeId, sourceId).storageKey

private val NotificationId.storageKey: String
    get() {
        val identity = "$sourceId:${app.id}:$instance".encodeToByteArray()
        return MessageDigest.getInstance("SHA-256").digest(identity).toHexString()
    }

private val MirroredNotification.terminal: Int get() = if (content == null) 1 else 0

private fun SQLiteDatabase.retainNotifications(
    preferences: NotificationPreferences,
    now: Instant,
) {
    val cutoff =
        preferences.retention
            .cutoff(now)
            .toEpochMilliseconds()
            .toString()
    delete("notification_event", "terminal = 0 AND observed_at <= ?", arrayOf(cutoff))
}

private fun SQLiteDatabase.createNotificationDismissal() {
    execSQL("CREATE TABLE notification_dismissal (scope TEXT, instance TEXT, PRIMARY KEY (scope, instance))")
}

private val notificationHistoryQuery =
    """
    SELECT item.instance, item.revision, item.payload, MAX(other.terminal), dismissal.instance IS NOT NULL
    FROM notification_event item
    JOIN notification_event other ON other.scope = item.scope AND other.instance = item.instance
    LEFT JOIN notification_dismissal dismissal ON dismissal.scope = item.scope AND dismissal.instance = item.instance
    WHERE item.scope = ? AND item.terminal = 0 AND item.revision = (
        SELECT MAX(snapshot.revision) FROM notification_event snapshot
        WHERE snapshot.scope = item.scope AND snapshot.instance = item.instance AND snapshot.terminal = 0
    )
    GROUP BY item.instance, item.revision
    """.trimIndent()

private fun eventContext(
    scope: String,
    instance: String,
    revision: Long,
): ByteArray = JSONArray(listOf("mirrorline/notification/1", scope, instance, revision)).toString().encodeToByteArray()

private fun Cursor.requireFingerprint(): String =
    getString(0) ?: throw PairingStorageException(IllegalStateException("Stored notification receipt is missing."))

private const val TERMINAL_COLUMN = 3
private const val DISMISSED_COLUMN = 4
