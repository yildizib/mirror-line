package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.application.ComparedPairing
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingLinkPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.time.Instant

class PairingTrust(
    private val keys: PairingDeviceKeys,
    private val now: () -> Instant,
) {
    /** Returns what this phone may compare, or null when the exchange is not this phone's own offer. */
    suspend fun checkOffer(
        exchange: PairingExchange,
        offer: PairingOffer,
        onPrimary: Boolean,
    ): PairingTerms? {
        val local = keys.publicKey()
        val expected = if (onPrimary) exchange.primaryPublicKey else exchange.sourcePublicKey
        return exchange.terms.takeIf { local == expected && exchange.isBoundTo(offer) }
    }

    /** The Source signs only the terms and nonces its own round compared. */
    suspend fun confirmSource(
        compared: ComparedPairing,
        exchange: PairingExchange,
    ): String? {
        if (!exchange.matches(compared) || checkOffer(exchange, exchange.transcript.offer, onPrimary = false) == null) {
            return null
        }
        return keys.sign(PairingComparison.agreed(compared.terms, compared.nonces, PairingPurpose.SourceConfirmation))
    }

    /** The Main approves only the terms and nonces its own round compared, and only after the Source confirmed them. */
    suspend fun signApproval(
        compared: ComparedPairing,
        exchange: PairingExchange,
    ): PairingApproval? {
        val transcript = exchange.transcript
        val checked = checkOffer(exchange, transcript.offer, onPrimary = true)
        if (checked == null || !exchange.matches(compared) || !hasSourceProof(exchange)) return null
        val validity = now() + PairingLinkPolicy.approvalValidity
        val approved = PairingComparison.agreed(compared.terms, compared.nonces, PairingPurpose.PrimaryApproval)
        val record = PairingEncoding.emptySourceAuthorization(transcript, exchange.revision, validity)
        return PairingApproval(exchange.revision, validity, keys.sign(approved), keys.sign(record))
    }

    fun verifyLinked(
        confirmed: PairingExchange,
        approval: PairingApproval,
        requireCurrent: Boolean = true,
    ): Boolean {
        val nonces = confirmed.nonces
        val transcript = confirmed.transcript
        val keysMatch =
            keys.fingerprint(confirmed.sourcePublicKey) == transcript.source.keyId &&
                keys.fingerprint(confirmed.primaryPublicKey) == transcript.primary.keyId
        val current = !requireCurrent || now() < approval.validUntil
        return nonces != null && keysMatch && current && approval.revision == confirmed.revision &&
            signedByPrimary(confirmed, nonces, approval)
    }

    private fun signedByPrimary(
        confirmed: PairingExchange,
        nonces: PairingNonces,
        approval: PairingApproval,
    ): Boolean {
        val confirmation = PairingComparison.agreed(confirmed.terms, nonces, PairingPurpose.PrimaryApproval)
        val record =
            PairingEncoding.emptySourceAuthorization(confirmed.transcript, approval.revision, approval.validUntil)
        return keys.verify(confirmed.primaryPublicKey, confirmation, approval.confirmationSignature) &&
            keys.verify(confirmed.primaryPublicKey, record, approval.authorizationSignature)
    }

    private fun PairingExchange.matches(compared: ComparedPairing): Boolean {
        val sameTerms = terms == compared.terms
        return sameTerms && nonces == compared.nonces
    }

    private fun PairingExchange.isBoundTo(offer: PairingOffer): Boolean =
        now() < offer.expiresAt && transcript.isConsistentWith(offer) &&
            keys.fingerprint(sourcePublicKey) == transcript.source.keyId &&
            keys.fingerprint(primaryPublicKey) == transcript.primary.keyId

    fun hasSourceProof(exchange: PairingExchange): Boolean {
        val source = exchange.sourceProof
        val nonces = exchange.nonces
        return source != null && nonces != null &&
            keys.verify(
                exchange.sourcePublicKey,
                PairingComparison.agreed(exchange.terms, nonces, PairingPurpose.SourceConfirmation),
                source,
            )
    }

    fun verifiedConsent(
        exchange: PairingExchange,
        signed: SignedSourceConsent?,
    ): SourceConsent? {
        if (signed == null) return SourceConsent()
        val bytes = PairingEncoding.sourceConsent(exchange.transcript, exchange.revision, signed.consent)
        return signed.consent.takeIf { keys.verify(exchange.sourcePublicKey, bytes, signed.signature) }
    }

    internal fun verifiedTransition(
        exchange: PairingExchange,
        transition: SignedLinkTransition?,
        authority: PrimaryAuthority,
    ): LinkTransition? {
        if (transition == null) return LinkTransition(LinkStatus.Active, 0, DeviceRole.Primary)
        val change = transition.change
        val transcript = exchange.transcript
        val bytes =
            PairingEncoding.linkTransition(
                transcript.offer.challengeId,
                transcript.source.deviceId,
                exchange.revision,
                change,
            )
        val verified =
            when (change.actor) {
                DeviceRole.Primary -> {
                    authority.verifies(keys, bytes, transition.signature)
                }

                DeviceRole.Source -> {
                    change.status == LinkStatus.Removed &&
                        keys.verify(exchange.sourcePublicKey, bytes, transition.signature)
                }

                DeviceRole.Companion -> {
                    false
                }
            }
        return change.takeIf { verified && it.revision > 0 }
    }
}
