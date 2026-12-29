package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice

@Suppress("TooManyFunctions") // One gateway offers every call of the pairing protocol.
interface PairingGateway {
    suspend fun createOffer(
        sourcePublicKey: String,
        device: SourceDevice,
    ): PairingResult<SourcePairingOffer>

    suspend fun claim(
        accessToken: String,
        offer: PairingOffer,
        primaryPublicKey: String,
        commitment: String,
    ): PairingResult<PairingExchange>

    suspend fun claimManual(
        accessToken: String,
        code: String,
        primaryPublicKey: String,
        commitment: String,
    ): PairingResult<PairingExchange>

    /** Sends the Source nonce. Sending the same nonce again after a lost response is harmless. */
    suspend fun revealSource(
        offer: SourcePairingOffer,
        nonce: PairingNonce,
    ): PairingResult<Unit>

    /** Sends the Main nonce. Sending the same nonce again after a lost response is harmless. */
    suspend fun revealPrimary(
        accessToken: String,
        challengeId: String,
        nonce: PairingNonce,
    ): PairingResult<Unit>

    suspend fun sourceProgress(offer: SourcePairingOffer): PairingResult<PairingProgress>

    suspend fun primaryProgress(
        accessToken: String,
        challengeId: String,
    ): PairingResult<PairingProgress>

    suspend fun confirmSource(
        offer: SourcePairingOffer,
        signature: String,
    ): PairingResult<Unit>

    /**
     * Withdraws a pairing the Source gave up on, so the Main can no longer approve it. Sending it again is
     * harmless. [PairingResult.Rejected] means nothing is left that could be approved; [PairingResult.Unavailable]
     * means the outcome is unknown and the Source should keep the attempt and try again.
     */
    suspend fun cancelSource(offer: SourcePairingOffer): PairingResult<SourceCancellation>

    suspend fun approve(
        accessToken: String,
        offer: PairingOffer,
        approval: PairingApproval,
    ): PairingResult<Unit>

    suspend fun updateSourceConsent(
        offer: SourcePairingOffer,
        consent: SourceConsent,
        signature: String,
    ): PairingResult<Unit>

    suspend fun sourceEligibility(accessToken: String): SourceEligibilityResult
}

/** What the server did with a cancel request that it understood. */
enum class SourceCancellation {
    /** The pairing is withdrawn; the Main can no longer approve it. */
    Cancelled,

    /** The Main approved first. The Source keeps that link and continues with it. */
    AlreadyLinked,
}

interface PairingDeviceKeys {
    suspend fun publicKey(): String

    suspend fun sign(bytes: ByteArray): String

    fun fingerprint(publicKey: String): String?

    fun verify(
        publicKey: String,
        bytes: ByteArray,
        signature: String,
    ): Boolean

    fun digest(bytes: ByteArray): ByteArray
}

class PairingStorageException(
    cause: Throwable,
) : Exception("Device pairing storage failed.", cause)

interface PairingAuthorityStore {
    suspend fun save(link: LinkedSource)

    suspend fun load(): LinkedSource?

    suspend fun clear()
}

data class LinkedSource(
    val offer: SourcePairingOffer,
    val exchange: PairingExchange,
    val approval: PairingApproval,
    val lifecycleRevision: Long = 0,
    val transferSequence: Long = 0,
)

class SourcePairingOffer(
    val offer: PairingOffer,
    val credential: String,
    val manualCode: String?,
)

class PairingExchange(
    val transcript: PairingTranscript,
    val sourcePublicKey: String,
    val primaryPublicKey: String,
    val revision: Long,
    val sourceProof: String?,
    val sourceDevice: SourceDevice,
    val commitment: String? = null,
    val sourceNonce: PairingNonce? = null,
    val primaryNonce: PairingNonce? = null,
) {
    val terms: PairingTerms get() = PairingTerms(transcript, sourceDevice)

    /** Both nonces, or null before they were revealed and for a link saved before the comparison existed. */
    val nonces: PairingNonces?
        get() = sourceNonce?.let { source -> primaryNonce?.let { PairingNonces(source, it) } }
}

class PairingProgress(
    val exchange: PairingExchange?,
    val approval: PairingApproval?,
    val consent: SignedSourceConsent?,
    val transition: SignedLinkTransition?,
    val transfers: List<SignedPrimaryTransfer>,
)

class SignedSourceConsent(
    val consent: SourceConsent,
    val signature: String,
)

sealed interface PairingResult<out T> {
    data class Success<T>(
        val value: T,
    ) : PairingResult<T>

    data object Rejected : PairingResult<Nothing>

    data object Unavailable : PairingResult<Nothing>
}
