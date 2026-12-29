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
        val owner = access.lock(token)
        val challenge = challenges.findByPublicId(id)
        val primary = owner?.let { primaries.findByAccountId(it.accountId) }
        if (owner == null || challenge == null || primary == null) return false
        val commitment = challenge.primaryCommitment
        val claimedKey = challenge.claimedPrimaryKey?.let(PairingPublicKey::parse)
        val owned = primary.isOwnedBy(owner) && challenge.primaryId == primary.id
        if (!owned || !challenge.isRevealable() || commitment == null || claimedKey == null) return false
        if (challenge.sourceNonce == null || !opens(commitment, claimedKey.id, nonce)) return false
        val stored = challenge.primaryNonce ?: nonce.value.also { challenge.primaryNonce = it }
        return stored == nonce.value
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
