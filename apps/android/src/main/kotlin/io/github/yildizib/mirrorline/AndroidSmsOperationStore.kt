package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.sms.application.SmsOperationStore
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.smsMultipartOutcome
import org.json.JSONArray
import java.security.MessageDigest

private const val OPERATIONS = "sms_operation"
private const val PARTS = "sms_operation_part"
private const val PENDING_OPERATION = "operation_key = ? AND status IN (?, ?)"

/** Source-side state for an operation, independent of mirrored events and delivery ACKs. */
internal class AndroidSmsOperationStore(
    context: Context,
    databaseName: String = "sms-operations.db",
) : SQLiteOpenHelper(context, databaseName, null, 2),
    SmsOperationStore {
    override fun onCreate(database: SQLiteDatabase) {
        database.createSmsOperationParts()
        database.execSQL(
            """
            CREATE TABLE sms_operation (
                operation_key TEXT PRIMARY KEY NOT NULL,
                permission TEXT NOT NULL,
                status TEXT NOT NULL
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(oldVersion == 1 && newVersion == 2) {
            "Unsupported SMS operation store upgrade: $oldVersion to $newVersion"
        }
        database.createSmsOperationParts()
    }

    override fun claim(operation: SmsOperation): Boolean {
        val values =
            ContentValues().apply {
                put("operation_key", operation.callbackKey())
                put("permission", operation.permission.sharingPermission.id)
                put("status", SmsActionStatus.Pending.name)
            }
        return writableDatabase.insertWithOnConflict(OPERATIONS, null, values, SQLiteDatabase.CONFLICT_IGNORE) != -1L
    }

    override fun status(operation: SmsOperation): SmsActionStatus =
        readableDatabase
            .query(
                OPERATIONS,
                arrayOf("status"),
                "operation_key = ? AND permission = ?",
                operation.lookup(),
                null,
                null,
                null,
            ).use { result ->
                if (result.moveToFirst()) SmsActionStatus.valueOf(result.getString(0)) else SmsActionStatus.Unknown
            }

    override fun record(
        operation: SmsOperation,
        status: SmsActionStatus,
    ) {
        require(status != SmsActionStatus.Unknown)
        val inProgress =
            when (status) {
                SmsActionStatus.Pending, SmsActionStatus.Uncertain -> arrayOf(SmsActionStatus.Pending.name)
                else -> arrayOf(SmsActionStatus.Pending.name, SmsActionStatus.Uncertain.name)
            }
        val placeholders = inProgress.joinToString(", ") { "?" }
        writableDatabase.update(
            OPERATIONS,
            ContentValues().apply { put("status", status.name) },
            "operation_key = ? AND permission = ? AND status IN ($placeholders)",
            operation.lookup() + inProgress,
        )
    }

    fun prepareParts(
        operation: SmsOperation,
        count: Int,
    ): Boolean =
        writableDatabase.transaction {
            require(count in 1..MAX_SMS_PARTS)
            val key = operation.callbackKey()
            val canPrepare = status(operation) == SmsActionStatus.Pending && !hasParts(key)
            if (canPrepare) {
                repeat(count) { index ->
                    val part =
                        ContentValues().apply {
                            put("operation_key", key)
                            put("part_index", index)
                        }
                    insertOrThrow(PARTS, null, part)
                }
            }
            canPrepare
        }

    fun recordPart(
        key: String,
        index: Int,
        success: Boolean,
    ) {
        writableDatabase.transaction {
            val part = ContentValues().apply { put("sent", success) }
            val changed =
                update(
                    PARTS,
                    part,
                    "operation_key = ? AND part_index = ? AND sent IS NULL",
                    arrayOf(key, index.toString()),
                )
            if (changed == 1) completeMultipart(key)
        }
    }
}

private fun SQLiteDatabase.hasParts(key: String): Boolean =
    rawQuery("SELECT 1 FROM sms_operation_part WHERE operation_key = ? LIMIT 1", arrayOf(key)).use { it.moveToFirst() }

private fun SQLiteDatabase.completeMultipart(key: String) {
    val (total, remaining, failures) =
        rawQuery(
            """
            SELECT count(*), count(*) - count(sent), count(CASE WHEN sent = 0 THEN 1 END)
            FROM sms_operation_part WHERE operation_key = ?
            """.trimIndent(),
            arrayOf(key),
        ).use { rows ->
            check(rows.moveToFirst())
            Triple(rows.getInt(0), rows.getInt(1), rows.getInt(2))
        }
    if (remaining == 0) {
        val status = smsMultipartOutcome(total, failures)
        val values = ContentValues().apply { put("status", status.name) }
        val states = arrayOf(key, SmsActionStatus.Pending.name, SmsActionStatus.Uncertain.name)
        update(OPERATIONS, values, PENDING_OPERATION, states)
    }
}

private fun SQLiteDatabase.createSmsOperationParts() {
    execSQL(
        """
        CREATE TABLE sms_operation_part (
            operation_key TEXT NOT NULL, part_index INTEGER NOT NULL, sent INTEGER,
            PRIMARY KEY (operation_key, part_index)
        )
        """.trimIndent(),
    )
}

private fun SmsOperation.lookup(): Array<String> = arrayOf(callbackKey(), permission.sharingPermission.id)

internal fun SmsOperation.callbackKey(): String {
    val fields =
        listOf(
            "mirrorline/sms/operation",
            scope.challengeId,
            scope.primaryId,
            scope.sourceId,
            scope.generation.toString(),
            operationId,
        )
    val bytes = JSONArray(fields).toString().encodeToByteArray()
    return MessageDigest.getInstance("SHA-256").digest(bytes).toHexString()
}
