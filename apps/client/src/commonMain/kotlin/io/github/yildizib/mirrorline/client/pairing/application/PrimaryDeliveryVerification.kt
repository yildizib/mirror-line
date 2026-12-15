package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.SignedRecipientKey
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlin.time.Clock
import kotlin.time.Instant

class PrimaryDeliveryVerification(
    private val gateway: PairingGateway,
    private val keys: PairingDeviceKeys,
    private val directory: DeliveryKeyGateway,
) {
    private val trust = PairingTrust(keys, Clock.System::now)

    suspend fun smsLink(
        token: String,
        challenge: String,
        category: SmsPermission,
    ): VerifiedLiveActionLink? = actionLink(token, challenge, category.sharingPermission)

    suspend fun actionLink(
        token: String,
        challenge: String,
        permission: SharingPermission,
    ): VerifiedLiveActionLink? {
        val proof = proof(token, challenge)?.takeIf { permission in it.consent.permissions }
        val device =
            proof?.let {
                val local = (directory.register(token, null) as? PairingResult.Success)?.value
                local?.takeIf { matchesLocal(it, proof) }
            }
        if (proof == null || device == null) return null
        val peer = (directory.peer(token, challenge, asSource = false) as? PairingResult.Success)?.value
        return peer
            ?.takeIf { verifyDeliveryPeer(keys, device.copy(deviceId = proof.peerId), proof.peerSigningKey, it) }
            ?.let {
                val link =
                    VerifiedDeliveryLink(
                        token,
                        challenge,
                        device,
                        it.binding,
                        proof.peerSigningKey,
                        proof.consent,
                        proof.lifecycleRevision,
                    )
                VerifiedLiveActionLink(link, proof.validUntil)
            }
    }

    internal suspend fun proof(
        token: String,
        challenge: String,
    ): DeliveryLinkProof? {
        val progress = (gateway.primaryProgress(token, challenge) as? PairingResult.Success)?.value
        val exchange = progress?.exchange?.takeIf { it.transcript.offer.challengeId == challenge } ?: return null
        return progress.approval?.takeIf { trust.hasSourceProof(exchange) && trust.verifyLinked(exchange, it) }?.let {
            val authority = verifiedPrimaryAuthority(exchange, progress.transfers, keys, progress.transition?.signature)
            val transition = authority?.let { trust.verifiedTransition(exchange, progress.transition, authority) }
            val consent = trust.verifiedConsent(exchange, progress.consent)
            val transcript = exchange.transcript
            if (consent != null && transition?.status == LinkStatus.Active) {
                DeliveryLinkProof(
                    transcript.primary.deviceId,
                    transcript.source.deviceId,
                    exchange.sourcePublicKey,
                    consent,
                    transition.revision,
                    it.validUntil,
                    transcript.accountId,
                )
            } else {
                null
            }
        }
    }
}

data class VerifiedLiveActionLink(
    val delivery: VerifiedDeliveryLink,
    val validUntil: Instant,
)

internal data class DeliveryLinkProof(
    val localId: String,
    val peerId: String,
    val peerSigningKey: String,
    val consent: SourceConsent,
    val lifecycleRevision: Long,
    val validUntil: Instant,
    val accountId: String,
)

internal fun matchesLocal(
    device: DeliveryDevice,
    proof: DeliveryLinkProof,
): Boolean = device.deviceId == proof.localId && device.accountId == proof.accountId

internal fun verifyDeliveryPeer(
    keys: PairingDeviceKeys,
    device: DeliveryDevice,
    peerSigningKey: String,
    peer: SignedRecipientKey,
): Boolean {
    val fingerprint = keys.fingerprint(peerSigningKey)
    return fingerprint != null && peer.binding.device == device.copy(signingKeyId = fingerprint) &&
        keys.verify(peerSigningKey, peer.binding.signedBytes(), peer.signature)
}
