package io.github.yildizib.mirrorline

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import io.github.yildizib.mirrorline.client.account.application.SessionStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

private const val KEYSTORE = "AndroidKeyStore"
private const val SESSION_KEY = "mirrorline-primary-session"
private const val CIPHERTEXT = "primary_ciphertext"
private const val GCM_TAG_BITS = 128
private const val AES_KEY_BITS = 256
private const val NONCE_BYTES = 12

internal class AndroidSessionStore(
    context: Context,
) : SessionStore {
    private val preferences = context.getSharedPreferences("mirrorline-session", Context.MODE_PRIVATE)

    override suspend fun read(): PrimarySession? =
        storage {
            preferences.getString(CIPHERTEXT, null)?.let { encoded ->
                val bytes = Base64.getDecoder().decode(encoded)
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                val nonce = GCMParameterSpec(GCM_TAG_BITS, bytes.copyOf(NONCE_BYTES))
                cipher.init(Cipher.DECRYPT_MODE, key(), nonce)
                val json = JSONObject(cipher.doFinal(bytes, NONCE_BYTES, bytes.size - NONCE_BYTES).decodeToString())
                PrimarySession(json.getString("access"), json.getString("refresh"))
            }
        }

    override suspend fun write(session: PrimarySession) {
        storage {
            val json = JSONObject().put("access", session.accessToken).put("refresh", session.refreshToken)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key())
            val bytes = cipher.iv + cipher.doFinal(json.toString().encodeToByteArray())
            val success = preferences.edit().putString(CIPHERTEXT, Base64.getEncoder().encodeToString(bytes)).commit()
            if (!success) throw IOException("Could not persist the encrypted session.")
        }
    }

    override suspend fun clear() {
        storage {
            if (!preferences.edit().remove(CIPHERTEXT).commit()) throw IOException("Could not remove the session.")
        }
    }

    private fun key(): SecretKey {
        val keystore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        val existing = keystore.getKey(SESSION_KEY, null) as? SecretKey
        if (existing != null) return existing
        val spec =
            KeyGenParameterSpec
                .Builder(SESSION_KEY, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(AES_KEY_BITS)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE).apply { init(spec) }.generateKey()
    }

    private suspend fun <T> storage(operation: () -> T): T =
        withContext(Dispatchers.IO) {
            try {
                operation()
            } catch (failure: GeneralSecurityException) {
                throw SessionStorageException(failure)
            } catch (failure: IOException) {
                throw SessionStorageException(failure)
            } catch (failure: JSONException) {
                throw SessionStorageException(failure)
            } catch (failure: IllegalArgumentException) {
                throw SessionStorageException(failure)
            }
        }
}
