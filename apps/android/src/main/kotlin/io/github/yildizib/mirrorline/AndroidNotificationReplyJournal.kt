package io.github.yildizib.mirrorline

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days

/** Claim is durable before dispatch; a crash after claim is an uncertain outcome. */
internal class AndroidNotificationReplyJournal(
    context: Context,
    name: String = "notification-reply-journal.db",
) : SQLiteOpenHelper(context, name, null, 1) {
    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL(
            """
            CREATE TABLE notification_reply (
                scope TEXT NOT NULL, id TEXT NOT NULL, fingerprint TEXT NOT NULL, result TEXT NOT NULL,
                created_at INTEGER NOT NULL, PRIMARY KEY (scope, id)
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        error("Missing notification reply journal migration from $oldVersion to $newVersion.")
    }

    /** Returns a previous or conflicting outcome, or null when this caller acquired the operation. */
    fun claim(
        scope: String,
        id: String,
        fingerprint: String,
    ): NotificationReplyResult? =
        writableDatabase.transaction {
            val now = Clock.System.now()
            val cutoff = (now - 1.days).toEpochMilliseconds().toString()
            delete("notification_reply", "created_at <= ?", arrayOf(cutoff))
            val previous = previousResult(scope, id, fingerprint)
            if (previous == null) {
                val uncertain = NotificationReplyResult.Uncertain.name
                val values = arrayOf<Any>(scope, id, fingerprint, uncertain, now.toEpochMilliseconds())
                execSQL("INSERT INTO notification_reply VALUES (?, ?, ?, ?, ?)", values)
            }
            previous
        }

    fun finish(
        scope: String,
        id: String,
        result: NotificationReplyResult,
    ) {
        val query = "UPDATE notification_reply SET result = ? WHERE scope = ? AND id = ?"
        writableDatabase.execSQL(query, arrayOf(result.name, scope, id))
    }
}

private fun SQLiteDatabase.previousResult(
    scope: String,
    id: String,
    fingerprint: String,
): NotificationReplyResult? {
    val query = "SELECT fingerprint, result FROM notification_reply WHERE scope = ? AND id = ?"
    return rawQuery(query, arrayOf(scope, id)).use { rows ->
        when {
            !rows.moveToFirst() -> null
            rows.getString(0) != fingerprint -> NotificationReplyResult.Rejected
            else -> NotificationReplyResult.valueOf(rows.getString(1))
        }
    }
}
