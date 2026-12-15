package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

class PairingTrust(
    private val keys: PairingDeviceKeys,
    private val now: () -> Instant,
) {
    suspend fun checkOffer(
        exchange: PairingExchange,
        offer: PairingOffer,
        onPrimary: Boolean,
    ): String? {
        val local = keys.publicKey()
        val expected = if (onPrimary) exchange.primaryPublicKey else exchange.sourcePublicKey
        if (local != expected || !exchange.isBoundTo(offer)) return null
        val transcript = PairingEncoding.transcript(exchange.transcript, PairingPurpose.Comparison)
        return PairingEncoding.comparisonCode(keys.digest(transcript))
    }

    suspend fun confirmSource(exchange: PairingExchange): String? {
        val transcript = exchange.transcript
        if (checkOffer(exchange, transcript.offer, onPrimary = false) == null) return null
        return keys.sign(PairingEncoding.transcript(transcript, PairingPurpose.SourceConfirmation))
    }

    suspend fun signApproval(exchange: PairingExchange): PairingApproval? {
        val transcript = exchange.transcript
        val checked = checkOffer(exchange, transcript.offer, onPrimary = true)
        if (checked == null || !hasSourceProof(exchange)) return null
        val validity = now() + 1.hours
        val approval = keys.sign(PairingEncoding.transcript(transcript, PairingPurpose.PrimaryApproval))
        val record = PairingEncoding.emptySourceAuthorization(transcript, exchange.revision, validity)
        return PairingApproval(exchange.revision, validity, approval, keys.sign(record))
    }

    fun verifyLinked(
        confirmed: PairingExchange,
        approval: PairingApproval,
    ): Boolean {
        val transcript = confirmed.transcript
        val confirmation = PairingEncoding.transcript(transcript, PairingPurpose.PrimaryApproval)
        val record = PairingEncoding.emptySourceAuthorization(transcript, approval.revision, approval.validUntil)
        return approval.revision == confirmed.revision && now() < approval.validUntil &&
            keys.verify(confirmed.primaryPublicKey, confirmation, approval.confirmationSignature) &&
            keys.verify(confirmed.primaryPublicKey, record, approval.authorizationSignature)
    }

    private fun PairingExchange.isBoundTo(offer: PairingOffer): Boolean =
        now() < offer.expiresAt && transcript.isConsistentWith(offer) &&
            keys.fingerprint(sourcePublicKey) == transcript.source.keyId &&
            keys.fingerprint(primaryPublicKey) == transcript.primary.keyId

    fun hasSourceProof(exchange: PairingExchange): Boolean {
        val source = exchange.sourceProof ?: return false
        val proof = PairingEncoding.transcript(exchange.transcript, PairingPurpose.SourceConfirmation)
        return keys.verify(exchange.sourcePublicKey, proof, source)
    }

    fun verifiedConsent(
        exchange: PairingExchange,
        signed: SignedSourceConsent?,
    ): SourceConsent? {
        if (signed == null) return SourceConsent()
        val bytes = PairingEncoding.sourceConsent(exchange.transcript, exchange.revision, signed.consent)
        return signed.consent.takeIf { keys.verify(exchange.sourcePublicKey, bytes, signed.signature) }
    }
}
