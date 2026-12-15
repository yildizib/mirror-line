package io.github.yildizib.mirrorline.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingClaimPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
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
        transcript: PairingTranscript,
        now: Instant,
    ): ClaimedPairing? =
        if (challenge.isOpenAt(now) && transcript.isConsistentWith(challenge.offer)) {
            ClaimedPairing(challenge, transcript)
        } else {
            null
        }

    fun confirmSource(
        claimed: ClaimedPairing,
        sourceSignature: String,
        now: Instant,
    ): ConfirmedPairing? {
        if (!claimed.pending.isOpenAt(now)) return null
        val transcript = claimed.transcript
        val proof = PairingEncoding.transcript(transcript, PairingPurpose.SourceConfirmation)
        val proofAccepted = verifier.verifies(transcript.source.keyId, proof, sourceSignature)
        return if (proofAccepted) {
            ConfirmedPairing(claimed, sourceSignature)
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
        val transcript = claimed.transcript
        return claimed.pending.isOpenAt(now) && approval.validUntil > now &&
            verifiesApproval(transcript, approval) && verifiesAuthorization(transcript, approval)
    }

    private fun verifiesApproval(
        transcript: PairingTranscript,
        approval: PairingApproval,
    ): Boolean =
        verifier.verifies(
            transcript.primary.keyId,
            PairingEncoding.transcript(transcript, PairingPurpose.PrimaryApproval),
            approval.confirmationSignature,
        )

    private fun verifiesAuthorization(
        transcript: PairingTranscript,
        approval: PairingApproval,
    ): Boolean =
        verifier.verifies(
            transcript.primary.keyId,
            PairingEncoding.emptySourceAuthorization(transcript, approval.revision, approval.validUntil),
            approval.authorizationSignature,
        )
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
    val transcript: PairingTranscript,
)

class ConfirmedPairing internal constructor(
    val claimed: ClaimedPairing,
    val sourceSignature: String,
)

data class PairingApproval(
    val revision: Long,
    val validUntil: Instant,
    val confirmationSignature: String,
    val authorizationSignature: String,
)
