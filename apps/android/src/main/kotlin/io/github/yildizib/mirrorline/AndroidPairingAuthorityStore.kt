package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.security.GeneralSecurityException
import kotlin.time.Instant

private const val AUTHORITY_RECORD = "source_authority"
private const val REMOVAL_PENDING = "source_removal_pending"

/** One lock per process for every write to the Source authority, so saves and removals never interleave. */
private val authorityLock = Mutex()

internal class AndroidPairingAuthorityStore(
    private val context: Context,
    private val keys: AndroidPairingKeys,
    private val deliveryStore: AndroidDeliveryStore,
    private val smsOutbox: AndroidSmsOutbox = AndroidSmsOutbox(context),
) : PairingAuthorityStore {
    private val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
    private val encryption = AndroidKeystoreBox("mirrorline-pairing-authority")

    override suspend fun save(link: LinkedSource) {
        withContext(Dispatchers.IO) {
            authorityLock.withLock {
                if (preferences.getBoolean(REMOVAL_PENDING, false)) completePendingRemoval()
                val record = authorityRecord(link)
                val encrypted = encrypt(record)
                if (!preferences.edit().putString(AUTHORITY_RECORD, encrypted).commit()) {
                    throw PairingStorageException(IOException("Could not save Source authority."))
                }
            }
        }
    }

    /** A new link must not be saved over a removal that is still pending: the next load would erase it. */
    private suspend fun completePendingRemoval() {
        try {
            clearLocked()
        } catch (cause: PairingStorageException) {
            throw PairingStorageException(
                IOException("Source removal is still pending, so the new link was not saved.", cause),
            )
        }
    }

    private fun authorityRecord(link: LinkedSource): JSONObject {
        val exchange = link.exchange
        val approval = link.approval
        val transcript = exchange.transcript
        return JSONObject()
            .put("accountId", transcript.accountId)
            .put("challengeId", transcript.offer.challengeId)
            .put("expiresAt", transcript.offer.expiresAt.toString())
            .put("credential", link.offer.credential)
            .put("sourceId", transcript.source.deviceId)
            .put("sourcePublicKey", exchange.sourcePublicKey)
            .put("primaryId", transcript.primary.deviceId)
            .put("primaryPublicKey", exchange.primaryPublicKey)
            .put("revision", approval.revision)
            .put("validUntil", approval.validUntil.toString())
            .put("confirmationSignature", approval.confirmationSignature)
            .put("authorizationSignature", approval.authorizationSignature)
            .put("sourceNonce", exchange.sourceNonce?.value)
            .put("primaryNonce", exchange.primaryNonce?.value)
            .put("sourceModel", exchange.sourceDevice.model)
            .put("sourceAndroid", exchange.sourceDevice.androidVersion)
            .put("lifecycleRevision", link.lifecycleRevision)
            .put("transferSequence", link.transferSequence)
    }

    override suspend fun load(): LinkedSource? =
        withContext(Dispatchers.IO) {
            // The marker is checked and any pending removal finished in one critical section with save().
            authorityLock.withLock {
                if (preferences.getBoolean(REMOVAL_PENDING, false)) {
                    clearLocked()
                    null
                } else {
                    preferences.getString(AUTHORITY_RECORD, null)?.let(::parseRecord)
                }
            }
        }

    private fun parseRecord(encrypted: String): LinkedSource? =
        try {
            parse(JSONObject(decrypt(encrypted)))
        } catch (cause: JSONException) {
            throw PairingStorageException(cause)
        } catch (cause: IllegalArgumentException) {
            throw PairingStorageException(cause)
        }

    /** Removes this link's record, grants, outboxes and its record key. Device signing and recipient keys are kept. */
    override suspend fun clear() {
        withContext(Dispatchers.IO) {
            authorityLock.withLock { clearLocked() }
        }
    }

    /** Runs under [authorityLock]. Callers must hold it so a save cannot interleave with a removal. */
    private suspend fun clearLocked() {
        try {
            requireCommit(preferences.edit().putBoolean(REMOVAL_PENDING, true).commit())
            // Stop sharing before anything else: this link's grants, then its outbox and status.
            requireCommit(AndroidNotificationGrants(context).clear())
            deliveryStore.clearOutbox()
            AndroidDeviceStatusStore(context).use { it.clearPending() }
            smsOutbox.clear()
            AndroidCallStore(context).use { it.clearSource() }
            AndroidNotificationOutbox(context).use { it.clear() }
            encryption.clear()
            val editor = preferences.edit().remove(AUTHORITY_RECORD).remove(REMOVAL_PENDING)
            requireCommit(editor.commit())
        } catch (cause: IOException) {
            throw PairingStorageException(cause)
        } catch (cause: GeneralSecurityException) {
            throw PairingStorageException(cause)
        }
    }

    private fun requireCommit(committed: Boolean) {
        if (!committed) throw IOException("Could not persist Source cleanup.")
    }

    private fun decrypt(encrypted: String): String =
        try {
            encryption.decrypt(encrypted).decodeToString()
        } catch (cause: IOException) {
            throw PairingStorageException(cause)
        } catch (cause: GeneralSecurityException) {
            throw PairingStorageException(cause)
        }

    private fun parse(record: JSONObject): LinkedSource? {
        val credential = record.optString("credential").takeIf(String::isNotEmpty) ?: return null
        val sourceKey = record.getString("sourcePublicKey")
        val primaryKey = record.getString("primaryPublicKey")
        val source = PairingParty(record.getString("sourceId"), requireNotNull(keys.fingerprint(sourceKey)))
        val primary = PairingParty(record.getString("primaryId"), requireNotNull(keys.fingerprint(primaryKey)))
        val expiresAt = Instant.parse(record.getString("expiresAt"))
        val offer = PairingOffer(record.getString("challengeId"), source.keyId, expiresAt)
        val transcript = PairingTranscript(offer, record.getString("accountId"), source, primary)
        val revision = record.getLong("revision")
        val approval =
            PairingApproval(
                revision,
                Instant.parse(record.getString("validUntil")),
                record.getString("confirmationSignature"),
                record.getString("authorizationSignature"),
            )
        // A record saved before the comparison protocol has no nonces. It loads, so it can be removed, but never verifies.
        val device =
            record.optString("sourceModel").takeIf(String::isNotEmpty)?.let {
                SourceDevice(it, record.getString("sourceAndroid"))
            } ?: SourceDevice.of("", "", "")
        val exchange =
            PairingExchange(
                transcript,
                sourceKey,
                primaryKey,
                revision,
                null,
                device,
                null,
                record.optString("sourceNonce").takeIf(String::isNotEmpty)?.let(::PairingNonce),
                record.optString("primaryNonce").takeIf(String::isNotEmpty)?.let(::PairingNonce),
            )
        val lifecycleRevision = record.optLong("lifecycleRevision")
        val transferSequence = record.optLong("transferSequence")
        val access = SourcePairingOffer(offer, credential, null)
        return LinkedSource(access, exchange, approval, lifecycleRevision, transferSequence)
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
