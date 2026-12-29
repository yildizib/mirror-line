package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent

interface PairingGateway {
    suspend fun createOffer(sourcePublicKey: String): PairingResult<SourcePairingOffer>

    suspend fun claim(
        accessToken: String,
        offer: PairingOffer,
        primaryPublicKey: String,
    ): PairingResult<PairingExchange>

    suspend fun claimManual(
        accessToken: String,
        code: String,
        primaryPublicKey: String,
    ): PairingResult<PairingExchange>

    suspend fun sourceProgress(offer: SourcePairingOffer): PairingResult<PairingProgress>

    suspend fun primaryProgress(
        accessToken: String,
        challengeId: String,
    ): PairingResult<PairingProgress>

    suspend fun confirmSource(
        offer: SourcePairingOffer,
        signature: String,
    ): PairingResult<Unit>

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
)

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
