package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.security.MessageDigest
import java.time.Clock
import java.util.UUID

/**
 * Stores each phone's nonce once and enforces the order of the rounds: the Source reveals first, and the
 * Main reveals only a nonce that opens its commitment. This is order enforcement for honest operation. The
 * phones do not rely on it: a dishonest server is not bound by these checks, and the guarantee against it
 * comes from the rounds each phone runs itself (commit, reveal, open).
 */
@Service
internal class PairingReveals(
    private val challenges: PairingChallengeRows,
    private val primaries: PairingPrimaryRows,
    private val access: PrimaryPairingAccess,
    private val tokens: OpaqueSessionTokens,
    private val clock: Clock,
) {
    @Transactional
    fun revealSource(
        id: UUID,
        credential: String,
        nonce: PairingNonce,
    ): Boolean {
        val challenge = challenges.findByPublicId(id)?.takeIf { it.sourceCredentialHash == tokens.hash(credential) }
        if (challenge == null || !challenge.isRevealable() || challenge.primaryCommitment == null) return false
        val stored = challenge.sourceNonce ?: nonce.value.also { challenge.sourceNonce = it }
        return stored == nonce.value
    }

    @Transactional
    fun revealPrimary(
        token: String,
        id: UUID,
        nonce: PairingNonce,
    ): Boolean {
        val challenge = revealableByOwner(token, id)
        return challenge != null && opensCommitment(challenge, nonce) && storeOnce(challenge, nonce)
    }

    private fun opensCommitment(
        challenge: PairingChallengeRow,
        nonce: PairingNonce,
    ): Boolean {
        val commitment = challenge.primaryCommitment
        val keyId = challenge.claimedPrimaryKey?.let(PairingPublicKey::parse)?.id
        return commitment != null && keyId != null && opens(commitment, keyId, nonce)
    }

    private fun storeOnce(
        challenge: PairingChallengeRow,
        nonce: PairingNonce,
    ): Boolean {
        val stored = challenge.primaryNonce ?: nonce.value.also { challenge.primaryNonce = it }
        return stored == nonce.value
    }

    /** The challenge this Main claimed, once the Source revealed and while it can still be revealed. */
    private fun revealableByOwner(
        token: String,
        id: UUID,
    ): PairingChallengeRow? {
        val owner = access.lock(token)
        val challenge = challenges.findByPublicId(id)
        val primary = owner?.let { primaries.findByAccountId(it.accountId) }
        val owned =
            owner != null && primary != null && challenge != null &&
                primary.isOwnedBy(owner) && challenge.primaryId == primary.id
        return challenge?.takeIf { owned && it.isRevealable() && it.sourceNonce != null }
    }

    private fun PairingChallengeRow.isRevealable(): Boolean =
        pairingVersion == CURRENT_VERSION && consumedAt == null && expiresAt > clock.instant()

    private fun opens(
        commitment: String,
        primaryKeyId: String,
        nonce: PairingNonce,
    ): Boolean {
        val bytes = PairingComparison.commitment(primaryKeyId, nonce)
        return MessageDigest.getInstance("SHA-256").digest(bytes).toHexString() == commitment
    }
}
