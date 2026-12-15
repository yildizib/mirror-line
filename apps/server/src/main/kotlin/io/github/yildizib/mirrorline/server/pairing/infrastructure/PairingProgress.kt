package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.util.UUID

@Service
@Transactional(readOnly = true)
internal class PairingProgress(
    private val challenges: PairingChallengeRows,
    private val primaries: PairingPrimaryRows,
    private val sources: PairedSourceRows,
    private val access: PrimaryPairingAccess,
    private val tokens: OpaqueSessionTokens,
    private val clock: Clock,
    private val transfers: PrimaryTransferRows,
) {
    fun forSource(
        id: UUID,
        credential: String,
    ): PairingProgressView? {
        val row = open(id)
        if (row == null || row.sourceCredentialHash != tokens.hash(credential)) return null
        val primaryId = row.primaryId
        return if (primaryId == null) {
            PairingProgressView()
        } else {
            val primary = primaries.findById(primaryId).orElse(null)
            primary?.takeIf { access.generationIsCurrent(it.accountId, it.authorityGeneration) }?.let { view(row, it) }
        }
    }

    @Transactional
    fun forPrimary(
        id: UUID,
        token: String,
    ): PairingProgressView? {
        val owner = access.lock(token)
        val row = open(id)
        if (owner == null || row == null) return null
        val primary = primaries.findByAccountId(owner.accountId)
        return primary?.takeIf { it.isOwnedBy(owner) && row.primaryId == it.id }?.let { view(row, it) }
    }

    private fun open(id: UUID): PairingChallengeRow? {
        val now = clock.instant()
        val row = challenges.readByPublicId(id) ?: return null
        val linked = row.consumedAt?.let { sources.findByChallengeId(id) }
        val validUntil = linked?.validUntil ?: row.expiresAt
        val blocked = linked != null && linked.linkStatus != LinkStatus.Active
        return row.takeIf { blocked || now < validUntil }
    }

    private fun view(
        row: PairingChallengeRow,
        primary: PairingPrimaryRow,
    ): PairingProgressView {
        val enrolledKey = row.claimedPrimaryKey ?: primary.signingKey
        val linked = row.consumedAt?.let { sources.findByChallengeId(row.publicId) }
        val proofs =
            if (linked != null && enrolledKey != primary.signingKey) {
                transfers
                    .findByPrimaryIdOrderBySequence(primary.id)
                    .dropWhile { it.previousKey != enrolledKey }
                    .map { it.proof(primary) }
            } else {
                emptyList()
            }
        return PairingProgressView(
            ClaimedExchange(
                row.transcript(primary),
                row.sourceKey,
                enrolledKey,
                checkNotNull(row.expectedRevision),
                row.sourceProof,
            ),
            linked,
            proofs,
        )
    }
}

internal class PairingProgressView(
    val exchange: ClaimedExchange? = null,
    val linked: PairedSourceRow? = null,
    val transfers: List<SignedPrimaryTransfer> = emptyList(),
)

internal fun PairingChallengeRow.transcript(primary: PairingPrimaryRow): PairingTranscript {
    val sourceKey = checkNotNull(PairingPublicKey.parse(sourceKey))
    val primaryKey = checkNotNull(PairingPublicKey.parse(claimedPrimaryKey ?: primary.signingKey))
    return PairingTranscript(
        offer(sourceKey),
        primary.accountPublicId.toString(),
        PairingParty(sourceDeviceId.toString(), sourceKey.id),
        PairingParty(primary.devicePublicId.toString(), primaryKey.id),
    )
}
