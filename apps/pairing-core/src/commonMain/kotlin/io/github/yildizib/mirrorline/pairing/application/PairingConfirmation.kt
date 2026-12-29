package io.github.yildizib.mirrorline.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingClaimPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import kotlin.time.Instant

fun interface PairingProofVerifier {
    fun verifies(
        keyId: String,
        bytes: ByteArray,
        signature: String,
    ): Boolean
}

class PairingConfirmation(
    private val verifier: PairingProofVerifier,
) {
    fun claim(
        challenge: PendingPairing,
        terms: PairingTerms,
        now: Instant,
    ): ClaimedPairing? =
        if (challenge.isOpenAt(now) && terms.transcript.isConsistentWith(challenge.offer)) {
            ClaimedPairing(challenge, terms)
        } else {
            null
        }

    fun confirmSource(
        claimed: ClaimedPairing,
        nonces: PairingNonces,
        sourceSignature: String,
        now: Instant,
    ): ConfirmedPairing? {
        if (!claimed.pending.isOpenAt(now)) return null
        val proof = PairingComparison.agreed(claimed.terms, nonces, PairingPurpose.SourceConfirmation)
        val proofAccepted = verifier.verifies(claimed.terms.transcript.source.keyId, proof, sourceSignature)
        return if (proofAccepted) {
            ConfirmedPairing(claimed, nonces, sourceSignature)
        } else {
            null
        }
    }

    fun authorize(
        confirmed: ConfirmedPairing,
        approval: PairingApproval,
        now: Instant,
    ): Boolean {
        val claimed = confirmed.claimed
        val transcript = claimed.terms.transcript
        val keyId = transcript.primary.keyId
        val agreed = PairingComparison.agreed(claimed.terms, confirmed.nonces, PairingPurpose.PrimaryApproval)
        val grant = PairingEncoding.emptySourceAuthorization(transcript, approval.revision, approval.validUntil)
        return claimed.pending.isOpenAt(now) && approval.validUntil > now &&
            verifier.verifies(keyId, agreed, approval.confirmationSignature) &&
            verifier.verifies(keyId, grant, approval.authorizationSignature)
    }
}

class PendingPairing(
    val offer: PairingOffer,
    private val issuedAt: Instant,
) {
    internal fun isOpenAt(now: Instant): Boolean =
        PairingClaimPolicy.isOpen(issuedAt, now) && offer.expiresAt == PairingClaimPolicy.expiresAt(issuedAt)
}

class ClaimedPairing internal constructor(
    val pending: PendingPairing,
    val terms: PairingTerms,
)

class ConfirmedPairing internal constructor(
    val claimed: ClaimedPairing,
    val nonces: PairingNonces,
    val sourceSignature: String,
)

data class PairingApproval(
    val revision: Long,
    val validUntil: Instant,
    val confirmationSignature: String,
    val authorizationSignature: String,
)
