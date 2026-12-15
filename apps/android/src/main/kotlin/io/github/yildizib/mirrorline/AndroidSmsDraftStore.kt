package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.MessageDigest

internal class AndroidSmsDraftStore(
    context: Context,
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-sms-drafts"),
    preferenceName: String = "mirrorline-sms-drafts",
) : SmsDraftStore {
    private val preferences = context.getSharedPreferences(preferenceName, Context.MODE_PRIVATE)

    override suspend fun exists(key: SmsDraftKey): Boolean = access(key) { id, _ -> preferences.contains(id) }

    override suspend fun load(key: SmsDraftKey): String =
        access(key) { id, context ->
            preferences.getString(id, null)?.let { protection.decrypt(it, context).decodeToString() }.orEmpty()
        }

    override suspend fun save(
        key: SmsDraftKey,
        text: String,
    ) = access(key) { id, context ->
        val editor = preferences.edit()
        if (text.isEmpty()) {
            editor.remove(id)
        } else {
            editor.putString(id, protection.encrypt(text.encodeToByteArray(), context))
        }
        if (!editor.commit()) throw PairingStorageException(IOException("Could not save the SMS draft."))
    }

    private suspend fun <T> access(
        key: SmsDraftKey,
        operation: (String, ByteArray) -> T,
    ): T =
        draftStorageAccess.withLock {
            withContext(Dispatchers.IO) {
                val context = key.associatedData()
                try {
                    val id = MessageDigest.getInstance("SHA-256").digest(context).toHexString()
                    operation(id, context)
                } catch (cause: GeneralSecurityException) {
                    throw PairingStorageException(cause)
                } catch (cause: IllegalArgumentException) {
                    throw PairingStorageException(cause)
                }
            }
        }
}

private val draftStorageAccess = Mutex()

private fun SmsDraftKey.associatedData(): ByteArray =
    JSONArray(
        listOf(
            "mirrorline/sms/draft/1",
            scope.storageKey,
            conversation.sim.slot,
            conversation.sim.activationId,
            conversation.peerAddress,
        ),
    ).toString().encodeToByteArray()
