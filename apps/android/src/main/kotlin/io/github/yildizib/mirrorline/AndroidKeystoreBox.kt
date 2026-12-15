package io.github.yildizib.mirrorline

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

private const val KEYSTORE = "AndroidKeyStore"
private const val GCM_TAG_BITS = 128
private const val AES_KEY_BITS = 256
private const val NONCE_BYTES = 12

internal class AndroidKeystoreBox(
    private val alias: String,
) {
    fun encrypt(
        value: ByteArray,
        associatedData: ByteArray? = null,
    ): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        associatedData?.let(cipher::updateAAD)
        return Base64.getEncoder().encodeToString(cipher.iv + cipher.doFinal(value))
    }

    fun decrypt(
        encoded: String,
        associatedData: ByteArray? = null,
    ): ByteArray {
        val bytes = Base64.getDecoder().decode(encoded)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val nonce = GCMParameterSpec(GCM_TAG_BITS, bytes.copyOf(NONCE_BYTES))
        cipher.init(Cipher.DECRYPT_MODE, key(), nonce)
        associatedData?.let(cipher::updateAAD)
        return cipher.doFinal(bytes, NONCE_BYTES, bytes.size - NONCE_BYTES)
    }

    fun clear() {
        KeyStore.getInstance(KEYSTORE).apply { load(null) }.deleteEntry(alias)
    }

    private fun key(): SecretKey {
        val keystore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        val existing = keystore.getKey(alias, null) as? SecretKey
        if (existing != null) return existing
        val spec =
            KeyGenParameterSpec
                .Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(AES_KEY_BITS)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE).apply { init(spec) }.generateKey()
    }
}
