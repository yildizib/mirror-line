package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding

interface DeliveryEventGateway {
    suspend fun sendStatus(link: VerifiedDeliveryLink): PairingResult<Unit>

    suspend fun receiveStatus(link: VerifiedDeliveryLink): PairingResult<Int>
}

data class VerifiedDeliveryLink(
    val credential: String,
    val challengeId: String,
    val local: DeliveryDevice,
    val peer: RecipientKeyBinding,
    val peerSigningKey: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
)
