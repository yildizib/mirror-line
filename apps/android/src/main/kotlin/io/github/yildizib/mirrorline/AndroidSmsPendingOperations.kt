package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PendingSmsOperation
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingOperations
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.MessageDigest

internal class AndroidSmsPendingOperations(
    context: Context,
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-primary-sms-operations"),
    name: String = "mirrorline-primary-sms-operations",
) : SmsPendingOperations {
    private val preferences = context.getSharedPreferences(name, Context.MODE_PRIVATE)

    override suspend fun load(key: SmsPendingKey): PendingSmsOperation? = access(key) { id, aad -> read(key, id, aad) }

    override suspend fun claim(
        key: SmsPendingKey,
        operation: SmsOperation,
        draftText: String?,
    ): PendingSmsOperation? =
        access(key) { id, context ->
            require(operation.scope.challengeId == key.challenge)
            require((key.draft == null) == (draftText == null))
            if (preferences.contains(id)) return@access null
            val record = PendingSmsOperation(operation, draftText?.smsDraftDigest())
            val encrypted = protection.encrypt(record.encode(), context)
            val saved = preferences.edit().putString(id, encrypted).commit()
            if (!saved) throw IOException("Could not record SMS operation.")
            record
        }

    override suspend fun finish(
        key: SmsPendingKey,
        operation: SmsOperation,
    ) {
        access(key) { id, context ->
            if (read(key, id, context)?.operation == operation && !preferences.edit().remove(id).commit()) {
                throw IOException("Could not remove the completed SMS operation.")
            }
        }
    }

    private fun read(
        key: SmsPendingKey,
        id: String,
        context: ByteArray,
    ): PendingSmsOperation? =
        preferences.getString(id, null)?.let {
            val json = JSONObject(protection.decrypt(it, context).decodeToString())
            val scope =
                SmsActionScope(
                    key.challenge,
                    json.getString("primary"),
                    json.getString("source"),
                    json.getLong("generation"),
                )
            val operation =
                SmsOperation(
                    scope,
                    json.getString("id"),
                    SmsPermission.valueOf(json.getString("category")),
                    json.getInt("version"),
                )
            PendingSmsOperation(operation, json.optString("digest").ifEmpty { null })
        }

    private suspend fun <T> access(
        key: SmsPendingKey,
        operation: (String, ByteArray) -> T,
    ): T =
        pendingAccess.withLock {
            withContext(Dispatchers.IO) {
                val context = key.operationStorageContext()
                try {
                    val id = MessageDigest.getInstance("SHA-256").digest(context).toHexString()
                    operation(id, context)
                } catch (cause: GeneralSecurityException) {
                    throw PairingStorageException(cause)
                } catch (cause: IOException) {
                    throw PairingStorageException(cause)
                } catch (cause: JSONException) {
                    throw PairingStorageException(cause)
                } catch (cause: IllegalArgumentException) {
                    throw PairingStorageException(cause)
                }
            }
        }
}

private val pendingAccess = Mutex()

private fun SmsPendingKey.operationStorageContext(): ByteArray =
    JSONArray(listOf("mirrorline/sms/primary-pending/1", challenge, draft?.associatedData()?.decodeToString()))
        .toString()
        .encodeToByteArray()

private fun PendingSmsOperation.encode(): ByteArray =
    JSONObject()
        .put("primary", operation.scope.primaryId)
        .put("source", operation.scope.sourceId)
        .put("generation", operation.scope.generation)
        .put("id", operation.operationId)
        .put("category", operation.permission.name)
        .put("version", operation.version)
        .put("digest", draftDigest)
        .toString()
        .encodeToByteArray()
