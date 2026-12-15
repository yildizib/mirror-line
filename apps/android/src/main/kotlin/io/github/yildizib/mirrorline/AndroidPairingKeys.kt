package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.bouncycastle.asn1.ASN1ObjectIdentifier
import org.bouncycastle.asn1.x509.AlgorithmIdentifier
import org.bouncycastle.asn1.x509.SubjectPublicKeyInfo
import org.bouncycastle.crypto.params.Ed25519PrivateKeyParameters
import org.bouncycastle.crypto.params.Ed25519PublicKeyParameters
import org.bouncycastle.crypto.signers.Ed25519Signer
import org.bouncycastle.crypto.util.PublicKeyFactory
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

private const val PAIRING_SEED = "pairing_seed"
private const val PUBLIC_KEY_LENGTH = 59
private const val SIGNATURE_LENGTH = 86
private val ed25519Algorithm = AlgorithmIdentifier(ASN1ObjectIdentifier("1.3.101.112"))
private val pairingKeyLock = Any()

internal class AndroidPairingKeys(
    context: Context,
) : PairingDeviceKeys {
    private val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
    private val encryption = AndroidKeystoreBox("mirrorline-pairing-seed")
    private val encoder = Base64.getUrlEncoder().withoutPadding()

    override suspend fun publicKey(): String =
        withDeviceKey { key ->
            val raw = key.generatePublicKey().encoded
            val publicKey = SubjectPublicKeyInfo(ed25519Algorithm, raw)
            encoder.encodeToString(publicKey.encoded)
        }

    override suspend fun sign(bytes: ByteArray): String =
        withDeviceKey { key ->
            val signer = Ed25519Signer()
            signer.init(true, key)
            signer.update(bytes, 0, bytes.size)
            encoder.encodeToString(signer.generateSignature())
        }

    private suspend fun <T> withDeviceKey(block: (Ed25519PrivateKeyParameters) -> T): T =
        withContext(Dispatchers.IO) {
            try {
                block(signingKey())
            } catch (cause: IOException) {
                throw PairingStorageException(cause)
            } catch (cause: GeneralSecurityException) {
                throw PairingStorageException(cause)
            }
        }

    override fun fingerprint(publicKey: String): String? {
        val bytes = decode(publicKey, PUBLIC_KEY_LENGTH) ?: return null
        return digest(bytes).toHexString()
    }

    override fun verify(
        publicKey: String,
        bytes: ByteArray,
        signature: String,
    ): Boolean {
        val key = decode(publicKey, PUBLIC_KEY_LENGTH)
        val proof = decode(signature, SIGNATURE_LENGTH)
        if (key == null || proof == null) return false
        return try {
            val parameter = PublicKeyFactory.createKey(key) as? Ed25519PublicKeyParameters
            parameter?.let {
                val signer = Ed25519Signer()
                signer.init(false, it)
                signer.update(bytes, 0, bytes.size)
                signer.verifySignature(proof)
            } == true
        } catch (_: IOException) {
            false
        } catch (_: IllegalArgumentException) {
            false
        }
    }

    override fun digest(bytes: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(bytes)

    fun clear() {
        synchronized(pairingKeyLock) {
            encryption.clear()
            if (!preferences.edit().remove(PAIRING_SEED).commit()) {
                throw IOException("Could not clear device signing key.")
            }
        }
    }

    private fun signingKey(): Ed25519PrivateKeyParameters =
        synchronized(pairingKeyLock) {
            val saved = preferences.getString(PAIRING_SEED, null)
            if (saved == null) {
                val created = Ed25519PrivateKeyParameters(SecureRandom())
                val encrypted = encryption.encrypt(created.encoded)
                if (!preferences.edit().putString(PAIRING_SEED, encrypted).commit()) {
                    throw IOException("Could not save the device signing key.")
                }
                created
            } else {
                Ed25519PrivateKeyParameters(encryption.decrypt(saved))
            }
        }

    private fun decode(
        text: String,
        expectedLength: Int,
    ): ByteArray? {
        if (text.length != expectedLength) return null
        return try {
            Base64.getUrlDecoder().decode(text).takeIf { encoder.encodeToString(it) == text }
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}
