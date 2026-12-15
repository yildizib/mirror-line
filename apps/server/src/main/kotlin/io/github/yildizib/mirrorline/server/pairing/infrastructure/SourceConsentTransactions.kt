package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.util.UUID

@Service
internal class SourceConsentTransactions(
    private val challenges: PairingChallengeRows,
    private val primaries: PairingPrimaryRows,
    private val sources: PairedSourceRows,
    private val access: PrimaryPairingAccess,
    private val tokens: OpaqueSessionTokens,
    private val clock: Clock,
) {
    @Transactional
    fun update(
        id: UUID,
        credential: String,
        consent: SourceConsent,
        signature: String,
    ): Boolean {
        val challenge = challenges.readByPublicId(id)?.takeIf { it.sourceCredentialHash == tokens.hash(credential) }
        val primary = challenge?.primaryId?.let { primaries.findById(it).orElse(null) }
        if (challenge == null || primary == null ||
            !access.lockCurrentGeneration(primary.accountId, primary.authorityGeneration)
        ) {
            return false
        }
        val linked = sources.lockByChallengeId(id)?.takeIf { it.isActive(primary.id) }
        return linked?.let {
            val key = checkNotNull(PairingPublicKey.parse(it.sourceKey))
            val bytes = PairingEncoding.sourceConsent(challenge.transcript(primary), it.revision, consent)
            key.verifies(bytes, signature) && it.updateConsent(consent, signature)
        } == true
    }

    private fun PairedSourceRow.isActive(primary: Long): Boolean =
        primaryId == primary && linkStatus == LinkStatus.Active && clock.instant() < validUntil
}

internal fun PairedSourceRow.currentConsent(): SourceConsent {
    val ids = consentPermissions.split(',').toSet()
    return SourceConsent(consentRevision, SharingPermission.entries.filterTo(mutableSetOf()) { it.id in ids })
}

private fun PairedSourceRow.updateConsent(
    consent: SourceConsent,
    signature: String,
): Boolean {
    val current = currentConsent()
    if (consent.follows(current)) {
        consentRevision = consent.revision
        consentPermissions =
            consent.permissions
                .map(SharingPermission::id)
                .sorted()
                .joinToString(",")
        consentSignature = signature
        return true
    }
    return current == consent && consentSignature == signature
}
