package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import io.github.yildizib.mirrorline.client.account.application.SessionStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.security.GeneralSecurityException

private const val SESSION_KEY = "mirrorline-primary-session"
private const val CIPHERTEXT = "primary_ciphertext"

internal class AndroidSessionStore(
    context: Context,
) : SessionStore {
    private val preferences = context.getSharedPreferences("mirrorline-session", Context.MODE_PRIVATE)
    private val encryption = AndroidKeystoreBox(SESSION_KEY)

    override suspend fun read(): PrimarySession? =
        storage {
            preferences.getString(CIPHERTEXT, null)?.let { encoded ->
                val json = JSONObject(encryption.decrypt(encoded).decodeToString())
                PrimarySession(json.getString("access"), json.getString("refresh"))
            }
        }

    override suspend fun write(session: PrimarySession) {
        storage {
            val json = JSONObject().put("access", session.accessToken).put("refresh", session.refreshToken)
            val encrypted = encryption.encrypt(json.toString().encodeToByteArray())
            val success = preferences.edit().putString(CIPHERTEXT, encrypted).commit()
            if (!success) throw IOException("Could not persist the encrypted session.")
        }
    }

    override suspend fun clear() {
        storage {
            if (!preferences.edit().remove(CIPHERTEXT).commit()) throw IOException("Could not remove the session.")
        }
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
