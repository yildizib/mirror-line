package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent

class SourceLinkSnapshot(
    val link: LinkedSource,
    val transition: LinkTransition,
    val consent: SourceConsent,
    val primarySigningKey: String = link.exchange.primaryPublicKey,
)

class SourceLinkVerification(
    private val gateway: PairingGateway,
    private val keys: PairingDeviceKeys,
    private val authority: PairingAuthorityStore,
    private val trust: PairingTrust,
) {
    suspend fun read(saved: LinkedSource): PairingResult<SourceLinkSnapshot> {
        val exchange = saved.exchange
        if (keys.publicKey() != exchange.sourcePublicKey ||
            !trust.verifyLinked(exchange, saved.approval, requireCurrent = false)
        ) {
            return PairingResult.Rejected
        }
        return when (val progress = gateway.sourceProgress(saved.offer)) {
            is PairingResult.Success -> verify(saved, progress.value)
            PairingResult.Rejected -> PairingResult.Rejected
            PairingResult.Unavailable -> PairingResult.Unavailable
        }
    }

    private suspend fun verify(
        saved: LinkedSource,
        progress: PairingProgress,
    ): PairingResult<SourceLinkSnapshot> {
        val exchange = saved.exchange
        val signing = verifiedPrimaryAuthority(exchange, progress.transfers, keys, progress.transition?.signature)
        val transferSequence =
            signing?.sequence?.takeIf { it >= saved.transferSequence } ?: return PairingResult.Rejected
        val transition = trust.verifiedTransition(exchange, progress.transition, signing)
        val sameLink = progress.exchange?.transcript == exchange.transcript && progress.approval == saved.approval
        return if (sameLink && transition != null && transition.revision >= saved.lifecycleRevision) {
            accept(saved, transition, progress.consent, transferSequence, signing.currentKey)
        } else {
            PairingResult.Rejected
        }
    }

    private suspend fun accept(
        saved: LinkedSource,
        transition: LinkTransition,
        signedConsent: SignedSourceConsent?,
        transferSequence: Long,
        primarySigningKey: String,
    ): PairingResult<SourceLinkSnapshot> {
        val active = transition.status == LinkStatus.Active
        val consent = if (active) trust.verifiedConsent(saved.exchange, signedConsent) else SourceConsent()
        return if (consent != null && (!active || trust.verifyLinked(saved.exchange, saved.approval))) {
            val observed = saved.copy(lifecycleRevision = transition.revision, transferSequence = transferSequence)
            when {
                transition.status == LinkStatus.Removed -> authority.clear()
                observed != saved -> authority.save(observed)
            }
            PairingResult.Success(SourceLinkSnapshot(observed, transition, consent, primarySigningKey))
        } else {
            PairingResult.Rejected
        }
    }
}
