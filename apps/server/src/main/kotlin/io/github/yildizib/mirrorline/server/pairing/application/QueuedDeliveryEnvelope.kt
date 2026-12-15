package io.github.yildizib.mirrorline.server.pairing.application

import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.io.encoding.Base64
import kotlin.time.Instant

internal data class QueuedDeliveryEnvelope(
    val version: Int,
    val messageId: String,
    val senderId: String,
    val recipientId: String,
    val authorityGeneration: Long,
    val recipientKeyId: String,
    val expiresAt: String,
    val purpose: String,
    val permission: String,
    val encapsulatedKey: String,
    val ciphertext: String,
    val signature: String,
) {
    fun decode(): DeliveryEnvelope? =
        try {
            val header = header()
            header?.let {
                val sealed = decodeCanonical(ciphertext, MAX_CIPHERTEXT_LENGTH)
                val encapsulation = decodeCanonical(encapsulatedKey, ENCAPSULATED_KEY_LENGTH)
                DeliveryEnvelope(it, encapsulation, sealed, decodeCanonical(signature, SIGNATURE_LENGTH))
            }
        } catch (_: IllegalArgumentException) {
            null
        }

    private fun header(): DeliveryHeader? {
        val purpose = DeliveryPurpose.entries.firstOrNull { it.wireName == purpose } ?: return null
        val permission = SharingPermission.entries.firstOrNull { it.id == permission }
        return permission?.let {
            DeliveryHeader(
                version,
                messageId,
                senderId,
                recipientId,
                authorityGeneration,
                recipientKeyId,
                Instant.parse(expiresAt),
                purpose,
                it,
            )
        }
    }
}

private const val MAX_CIPHERTEXT_LENGTH = 349526
private const val ENCAPSULATED_KEY_LENGTH = 43
private const val SIGNATURE_LENGTH = 86
private val wireEncoding = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT)

private fun decodeCanonical(
    value: String,
    limit: Int,
): ByteArray {
    require(value.length <= limit)
    val bytes = wireEncoding.decode(value)
    require(wireEncoding.encode(bytes) == value)
    return bytes
}
