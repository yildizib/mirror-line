package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.bouncycastle.crypto.AsymmetricCipherKeyPair
import java.io.IOException
import java.security.GeneralSecurityException
import java.util.Base64

private val recipientKeyLock = Any()

internal class AndroidRecipientKeys(
    context: Context,
    private val signing: PairingDeviceKeys,
    private val crypto: AndroidDeliveryCrypto,
) {
    private val preferences = context.getSharedPreferences("mirrorline-recipient-keys", Context.MODE_PRIVATE)
    private val encryption = AndroidKeystoreBox("mirrorline-recipient-keys")

    suspend fun proof(device: DeliveryDevice): Pair<RecipientKeyBinding, String> {
        require(signing.fingerprint(signing.publicKey()) == device.signingKeyId)
        val publicKey = Base64.getUrlEncoder().withoutPadding().encodeToString(crypto.publicKey(key(device)))
        val binding = RecipientKeyBinding(device, publicKey)
        return binding to signing.sign(binding.signedBytes())
    }

    suspend fun key(device: DeliveryDevice): AsymmetricCipherKeyPair =
        withContext(Dispatchers.IO) {
            try {
                synchronized(recipientKeyLock) { loadOrCreate(device) }
            } catch (cause: IOException) {
                throw PairingStorageException(cause)
            } catch (cause: GeneralSecurityException) {
                throw PairingStorageException(cause)
            }
        }

    fun clear() {
        synchronized(recipientKeyLock) {
            encryption.clear()
            if (!preferences.edit().clear().commit()) throw IOException("Could not clear delivery recipient keys.")
        }
    }

    private fun loadOrCreate(device: DeliveryDevice): AsymmetricCipherKeyPair {
        val slot = signing.digest(RecipientKeyBinding(device, "").signedBytes()).toHexString()
        val saved = preferences.getString(slot, null)
        if (saved != null) return crypto.restoreRecipientKey(encryption.decrypt(saved))
        val created = crypto.generateRecipientKey()
        val encrypted = encryption.encrypt(crypto.privateKey(created))
        if (!preferences.edit().putString(slot, encrypted).commit()) throw IOException("Could not save recipient key.")
        return created
    }
}
