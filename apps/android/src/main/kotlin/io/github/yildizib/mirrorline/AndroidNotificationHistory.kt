package io.github.yildizib.mirrorline

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import org.json.JSONArray
import java.security.MessageDigest

/** History and receipt are committed atomically; receipts remain independent of presentation retention. */
internal class AndroidNotificationHistory(
    context: Context,
    name: String = "mirrored-notifications.db",
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-notification-history"),
) : SQLiteOpenHelper(context, name, null, 1) {
    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL(
            """
            CREATE TABLE notification_event (
                scope TEXT NOT NULL, instance TEXT NOT NULL, revision INTEGER NOT NULL, payload TEXT NOT NULL,
                PRIMARY KEY (scope, instance, revision)
            )
            """.trimIndent(),
        )
        database.execSQL(
            "CREATE TABLE notification_receipt (scope TEXT, id TEXT, fingerprint TEXT, PRIMARY KEY (scope, id))",
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        error("Missing notification history migration from $oldVersion to $newVersion.")
    }

    fun commit(
        scope: String,
        receipt: String,
        fingerprint: String,
        event: MirroredNotification,
    ): Boolean =
        writableDatabase.transaction {
            val query = "SELECT fingerprint FROM notification_receipt WHERE scope = ? AND id = ?"
            val known = rawQuery(query, arrayOf(scope, receipt)).use { if (it.moveToFirst()) it.getString(0) else null }
            if (known != null) return@transaction known == fingerprint
            if (!record(scope, event)) return@transaction false
            execSQL("INSERT INTO notification_receipt VALUES (?, ?, ?)", arrayOf(scope, receipt, fingerprint))
            true
        }

    private fun SQLiteDatabase.record(
        scope: String,
        event: MirroredNotification,
    ): Boolean {
        val id = event.notification
        val identity = "${id.sourceId}:${id.app.id}:${id.instance}".encodeToByteArray()
        val key = MessageDigest.getInstance("SHA-256").digest(identity).toHexString()
        val query =
            """
            SELECT revision, payload FROM notification_event
            WHERE scope = ? AND instance = ? ORDER BY revision DESC LIMIT 1
            """.trimIndent()
        val previous =
            rawQuery(query, arrayOf(scope, key)).use { cursor ->
                if (cursor.moveToFirst()) {
                    val aad = eventContext(scope, key, cursor.getLong(0))
                    checkNotNull(NotificationEventJson.decode(protection.decrypt(cursor.getString(1), aad)))
                } else {
                    null
                }
            }
        if (previous?.revision == event.revision && previous != event) return false
        if (previous == null || event.advances(previous)) {
            val aad = eventContext(scope, key, event.revision)
            val payload = protection.encrypt(NotificationEventJson.encode(event), aad)
            val values = arrayOf<Any>(scope, key, event.revision, payload)
            execSQL("INSERT INTO notification_event VALUES (?, ?, ?, ?)", values)
        }
        return true
    }
}

private fun eventContext(
    scope: String,
    instance: String,
    revision: Long,
): ByteArray = JSONArray(listOf("mirrorline/notification/1", scope, instance, revision)).toString().encodeToByteArray()
