package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.SignedRecipientKey

interface DeliveryKeyGateway {
    suspend fun register(
        credential: String,
        sourceChallenge: String?,
    ): PairingResult<DeliveryDevice>

    suspend fun peer(
        credential: String,
        challengeId: String,
        asSource: Boolean,
    ): PairingResult<SignedRecipientKey>
}
