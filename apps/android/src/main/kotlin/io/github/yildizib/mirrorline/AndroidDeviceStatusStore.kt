package io.github.yildizib.mirrorline

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import android.database.sqlite.SQLiteOpenHelper
import androidx.core.database.sqlite.transaction
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import io.github.yildizib.mirrorline.delivery.domain.LowBattery
import io.github.yildizib.mirrorline.delivery.domain.StatusDeliveryEvent
import org.json.JSONArray
import java.security.GeneralSecurityException

internal class AndroidDeviceStatusStore(
    context: Context,
    name: String = "device-status.db",
    private val box: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-device-status"),
) : SQLiteOpenHelper(context, name, null, STATUS_DATABASE_VERSION) {
    override fun onCreate(database: SQLiteDatabase) {
        database.execSQL(
            """
            CREATE TABLE status_snapshot (
                scope TEXT PRIMARY KEY, payload TEXT NOT NULL, alerted TEXT
            )
            """.trimIndent(),
        )
        database.execSQL(
            """
            CREATE TABLE status_receipt (
                scope TEXT NOT NULL, id TEXT NOT NULL, fingerprint TEXT NOT NULL, PRIMARY KEY (scope, id)
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(
        database: SQLiteDatabase,
        oldVersion: Int,
        newVersion: Int,
    ) {
        check(newVersion == STATUS_DATABASE_VERSION && oldVersion in 1..2)
        if (oldVersion == 1) {
            database.execSQL("ALTER TABLE status_snapshot ADD COLUMN alerted TEXT")
        } else {
            database.protectAlertState(box)
        }
    }

    fun capture(
        scope: String,
        sample: DeviceStatus,
    ) {
        writableDatabase.transaction { retainNewer("source:$scope", sample, box) }
    }

    fun pending(scope: String): DeviceStatus? = readableDatabase.status("source:$scope", box)

    fun markSent(
        scope: String,
        sample: DeviceStatus,
    ) {
        writableDatabase.transaction {
            val key = "source:$scope"
            if (status(key, box) == sample) delete("status_snapshot", "scope = ?", arrayOf(key))
        }
    }

    fun clearPending() {
        writableDatabase.delete("status_snapshot", "scope LIKE 'source:%'", null)
    }

    fun latest(scope: String): DeviceStatus? = readableDatabase.status("primary:$scope", box)

    fun commit(
        scope: String,
        messageId: String,
        fingerprint: String,
        sample: DeviceStatus,
    ): StatusCommit =
        writableDatabase.transaction {
            val known =
                rawQuery(
                    "SELECT fingerprint FROM status_receipt WHERE scope = ? AND id = ?",
                    arrayOf(scope, messageId),
                ).use { if (it.moveToFirst()) it.getString(0) else null }
            if (known != null) {
                return@transaction if (known == fingerprint) StatusCommit.Known else StatusCommit.Conflict
            }
            val result = retainPrimary("primary:$scope", sample, box)
            execSQL("INSERT INTO status_receipt VALUES (?, ?, ?)", arrayOf(scope, messageId, fingerprint))
            result
        }
}

internal enum class StatusCommit { Known, Applied, LowBattery, Conflict }

private const val STATUS_DATABASE_VERSION = 3

private fun SQLiteDatabase.retainPrimary(
    key: String,
    sample: DeviceStatus,
    box: AndroidKeystoreBox,
): StatusCommit {
    val previous = status(key, box)
    if (previous != null && previous.observedAt >= sample.observedAt) return StatusCommit.Known
    val history = hasAlerted(key, box)
    val change = LowBattery(previous?.observedAt, history).observe(sample)
    val payload = box.encrypt(StatusDeliveryEvent.encode(sample), statusContext(key))
    val alertState =
        box.encrypt(
            change.next.alerted
                .toString()
                .encodeToByteArray(),
            alertContext(key),
        )
    val values = arrayOf(key, payload, alertState)
    execSQL("INSERT OR REPLACE INTO status_snapshot (scope, payload, alerted) VALUES (?, ?, ?)", values)
    return if (change.sendAlert) StatusCommit.LowBattery else StatusCommit.Applied
}

private fun SQLiteDatabase.hasAlerted(
    key: String,
    box: AndroidKeystoreBox,
): Boolean =
    rawQuery("SELECT alerted FROM status_snapshot WHERE scope = ?", arrayOf(key)).use { row ->
        val stored = if (row.moveToFirst()) row.getString(0) else null
        if (stored.isNullOrEmpty() || stored == "0") return@use false
        box.decrypt(stored, alertContext(key)).decodeToString().toBooleanStrict()
    }

private fun SQLiteDatabase.protectAlertState(box: AndroidKeystoreBox) {
    val keys =
        rawQuery("SELECT scope FROM status_snapshot WHERE alerted = 1", null).use { rows ->
            buildList { while (rows.moveToNext()) add(rows.getString(0)) }
        }
    for (key in keys) {
        val protected = box.encrypt("true".encodeToByteArray(), alertContext(key))
        execSQL("UPDATE status_snapshot SET alerted = ? WHERE scope = ?", arrayOf(protected, key))
    }
}

private fun SQLiteDatabase.status(
    key: String,
    box: AndroidKeystoreBox,
): DeviceStatus? =
    rawQuery("SELECT payload FROM status_snapshot WHERE scope = ?", arrayOf(key)).use { row ->
        if (!row.moveToFirst()) return@use null
        val plaintext = box.decrypt(row.getString(0), statusContext(key))
        checkNotNull(StatusDeliveryEvent.decode(plaintext))
    }

private fun SQLiteDatabase.retainNewer(
    key: String,
    sample: DeviceStatus,
    box: AndroidKeystoreBox,
) {
    val previous = status(key, box)
    if (previous != null && previous.observedAt >= sample.observedAt) return
    val payload = box.encrypt(StatusDeliveryEvent.encode(sample), statusContext(key))
    execSQL("INSERT OR REPLACE INTO status_snapshot (scope, payload) VALUES (?, ?)", arrayOf(key, payload))
}

private fun statusContext(key: String): ByteArray {
    val fields = JSONArray(listOf("mirrorline/device-status/1", key))
    return fields.toString().encodeToByteArray()
}

private fun alertContext(key: String): ByteArray {
    val fields = JSONArray(listOf("mirrorline/device-status-alert/1", key))
    return fields.toString().encodeToByteArray()
}

internal inline fun <T> withDeviceStatusStorage(block: () -> T): T =
    try {
        block()
    } catch (cause: SQLiteException) {
        throw PairingStorageException(cause)
    } catch (cause: GeneralSecurityException) {
        throw PairingStorageException(cause)
    }
