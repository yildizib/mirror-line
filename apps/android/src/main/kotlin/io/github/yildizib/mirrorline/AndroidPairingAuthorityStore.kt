package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException
import java.security.GeneralSecurityException

internal class AndroidPairingAuthorityStore(
    context: Context,
) : PairingAuthorityStore {
    private val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
    private val encryption = AndroidKeystoreBox("mirrorline-pairing-authority")

    override suspend fun save(
        exchange: PairingExchange,
        approval: PairingApproval,
    ) {
        withContext(Dispatchers.IO) {
            val transcript = exchange.transcript
            val record =
                JSONObject()
                    .put("accountId", transcript.accountId)
                    .put("challengeId", transcript.offer.challengeId)
                    .put("expiresAt", transcript.offer.expiresAt.toString())
                    .put("sourceId", transcript.source.deviceId)
                    .put("sourcePublicKey", exchange.sourcePublicKey)
                    .put("primaryId", transcript.primary.deviceId)
                    .put("primaryPublicKey", exchange.primaryPublicKey)
                    .put("revision", approval.revision)
                    .put("validUntil", approval.validUntil.toString())
                    .put("confirmationSignature", approval.confirmationSignature)
                    .put("authorizationSignature", approval.authorizationSignature)
            val encrypted = encrypt(record)
            if (!preferences.edit().putString("source_authority", encrypted).commit()) {
                throw PairingStorageException(IOException("Could not save Source authority."))
            }
        }
    }

    private fun encrypt(record: JSONObject): String =
        try {
            encryption.encrypt(record.toString().encodeToByteArray())
        } catch (cause: IOException) {
            throw PairingStorageException(cause)
        } catch (cause: GeneralSecurityException) {
            throw PairingStorageException(cause)
        }
}
