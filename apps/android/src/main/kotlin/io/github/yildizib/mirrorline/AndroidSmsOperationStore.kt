package io.github.yildizib.mirrorline

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import io.github.yildizib.mirrorline.sms.application.SmsOperationStore
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import org.json.JSONArray
import java.security.MessageDigest

private const val OPERATIONS = "sms_operation"

/** Source-side state for an operation, independent of mirrored events and delivery ACKs. */
internal class AndroidSmsOperationStore(
    context: Context,
    databaseName: String = "sms-operations.db",
) : SQLiteOpenHelper(context, databaseName, null, 1),
    SmsOperationStore {
    override fun onCreate(database: SQLiteDatabase) {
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
        error("Unsupported SMS operation store upgrade: $oldVersion to $newVersion")
    }

    override fun claim(operation: SmsOperation): Boolean {
        val values =
            ContentValues().apply {
                put("operation_key", operation.storageKey())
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
}

private fun SmsOperation.lookup(): Array<String> = arrayOf(storageKey(), permission.sharingPermission.id)

private fun SmsOperation.storageKey(): String {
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
