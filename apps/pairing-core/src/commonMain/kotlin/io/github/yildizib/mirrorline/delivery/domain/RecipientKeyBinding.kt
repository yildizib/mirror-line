package io.github.yildizib.mirrorline.delivery.domain

import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding

data class DeliveryDevice(
    val accountId: String,
    val deviceId: String,
    val generation: Long,
    val signingKeyId: String,
)

data class RecipientKeyBinding(
    val device: DeliveryDevice,
    val publicKey: String,
) {
    fun signedBytes(): ByteArray =
        PairingEncoding.encodeFields(
            listOf(
                "mirrorline/delivery/recipient-key/1",
                device.accountId,
                device.deviceId,
                device.generation.toString(),
                device.signingKeyId,
                publicKey,
            ).map(String::encodeToByteArray),
        )
}

data class SignedRecipientKey(
    val binding: RecipientKeyBinding,
    val signature: String,
)
