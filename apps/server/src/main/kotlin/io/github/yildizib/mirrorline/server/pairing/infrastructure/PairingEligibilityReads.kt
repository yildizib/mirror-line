package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.PairingQuota
import io.github.yildizib.mirrorline.server.account.infrastructure.PairingOwner
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional

@Service
internal class PairingEligibilityReads(
    private val access: PrimaryPairingAccess,
    private val primaries: PairingPrimaryRows,
    private val sources: PairedSourceRows,
    private val quota: PairingQuota,
) {
    // The account lock is taken as in approval, so a read cannot overtake an approval that commits first.
    // That lock is a pessimistic write lock, which PostgreSQL rejects in a read-only transaction,
    // so this transaction is read-write. The read provisions nothing and is advisory:
    // approval checks the quota again.
    @Transactional
    fun forMain(accessToken: String): SourceEligibility? {
        val owner = access.lock(accessToken) ?: return null
        return linkedCount(owner)?.let(::eligibility)
    }

    private fun eligibility(linked: Long): SourceEligibility {
        val eligible = quota.allowsNewLink(DeviceRole.Source, linked)
        return SourceEligibility(quota.sources, linked, eligible)
    }

    // Null means a replaced Main. A directory from an earlier authority generation holds no current links.
    private fun linkedCount(owner: PairingOwner): Long? {
        val primary = primaries.findByAccountId(owner.accountId)
        return when {
            primary == null || primary.authorityGeneration != owner.authorityGeneration -> 0L
            primary.isOwnedBy(owner) -> sources.quotaLinkCount(primary.id)
            else -> null
        }
    }
}

internal class SourceEligibility(
    val sourceLimit: Int,
    val sourceCount: Long,
    val eligible: Boolean,
)
