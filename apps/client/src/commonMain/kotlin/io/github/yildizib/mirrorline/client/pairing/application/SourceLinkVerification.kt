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

/**
 * What one check of a saved link established. [ServerRefused] is the only reading that comes from
 * the server rejecting the link; [NotVerified] means the local record failed its own checks.
 */
sealed interface SourceLinkReading {
    data class Observed(
        val snapshot: SourceLinkSnapshot,
    ) : SourceLinkReading

    data object ServerRefused : SourceLinkReading

    data object NotVerified : SourceLinkReading

    data object Unavailable : SourceLinkReading
}

class SourceLinkVerification(
    private val gateway: PairingGateway,
    private val keys: PairingDeviceKeys,
    private val authority: PairingAuthorityStore,
    private val trust: PairingTrust,
) {
    suspend fun read(saved: LinkedSource): PairingResult<SourceLinkSnapshot> =
        when (val reading = observe(saved)) {
            is SourceLinkReading.Observed -> PairingResult.Success(reading.snapshot)
            SourceLinkReading.ServerRefused, SourceLinkReading.NotVerified -> PairingResult.Rejected
            SourceLinkReading.Unavailable -> PairingResult.Unavailable
        }

    suspend fun observe(saved: LinkedSource): SourceLinkReading {
        val exchange = saved.exchange
        // A link saved before the comparison protocol has no nonces: it is never valid, only removable.
        val legacy = exchange.nonces == null
        if (keys.publicKey() != exchange.sourcePublicKey ||
            (!legacy && !trust.verifyLinked(exchange, saved.approval, requireCurrent = false))
        ) {
            return SourceLinkReading.NotVerified
        }
        return when (val progress = gateway.sourceProgress(saved.offer)) {
            is PairingResult.Success -> {
                if (legacy) verifyLegacyRemoval(saved, progress.value) else verify(saved, progress.value)
            }

            PairingResult.Rejected -> {
                SourceLinkReading.ServerRefused
            }

            PairingResult.Unavailable -> {
                SourceLinkReading.Unavailable
            }
        }
    }

    /** Reads a pre-comparison link only to finish its removal. Any other state stays not verified. */
    private suspend fun verifyLegacyRemoval(
        saved: LinkedSource,
        progress: PairingProgress,
    ): SourceLinkReading {
        val exchange = saved.exchange
        val signing = verifiedPrimaryAuthority(exchange, progress.transfers, keys, progress.transition?.signature)
        val transition = signing?.let { trust.verifiedTransition(exchange, progress.transition, it) }
        val removed = transition?.takeIf { it.status == LinkStatus.Removed && it.revision >= saved.lifecycleRevision }
        if (signing == null || removed == null) return SourceLinkReading.NotVerified
        authority.clear()
        val observed = saved.copy(lifecycleRevision = removed.revision)
        return SourceLinkReading.Observed(SourceLinkSnapshot(observed, removed, SourceConsent(), signing.currentKey))
    }

    private suspend fun verify(
        saved: LinkedSource,
        progress: PairingProgress,
    ): SourceLinkReading {
        val exchange = saved.exchange
        val signing = verifiedPrimaryAuthority(exchange, progress.transfers, keys, progress.transition?.signature)
        val transferSequence =
            signing?.sequence?.takeIf { it >= saved.transferSequence } ?: return SourceLinkReading.NotVerified
        val transition = trust.verifiedTransition(exchange, progress.transition, signing)
        val sameLink = progress.exchange?.transcript == exchange.transcript && progress.approval == saved.approval
        return if (sameLink && transition != null && transition.revision >= saved.lifecycleRevision) {
            accept(saved, transition, progress.consent, transferSequence, signing.currentKey)
        } else {
            SourceLinkReading.NotVerified
        }
    }

    private suspend fun accept(
        saved: LinkedSource,
        transition: LinkTransition,
        signedConsent: SignedSourceConsent?,
        transferSequence: Long,
        primarySigningKey: String,
    ): SourceLinkReading {
        val active = transition.status == LinkStatus.Active
        val consent = if (active) trust.verifiedConsent(saved.exchange, signedConsent) else SourceConsent()
        return if (consent != null && (!active || trust.verifyLinked(saved.exchange, saved.approval))) {
            val observed = saved.copy(lifecycleRevision = transition.revision, transferSequence = transferSequence)
            when {
                transition.status == LinkStatus.Removed -> authority.clear()
                observed != saved -> authority.save(observed)
            }
            SourceLinkReading.Observed(SourceLinkSnapshot(observed, transition, consent, primarySigningKey))
        } else {
            SourceLinkReading.NotVerified
        }
    }
}
