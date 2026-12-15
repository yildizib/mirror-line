package io.github.yildizib.mirrorline.delivery.domain

import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.time.Instant

private const val ENCAPSULATED_KEY_BYTES = 32
private const val SIGNATURE_BYTES = 64
private const val MIN_CIPHERTEXT_BYTES = 16
private const val MAX_CIPHERTEXT_BYTES = 256 * 1024
private val deviceIdFormat = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")
private val keyIdFormat = Regex("[0-9a-f]{64}")

enum class DeliveryPurpose(
    val wireName: String,
) {
    Event("event"),
    Action("action"),
    ActionResult("action-result"),
}

data class DeliveryHeader(
    val version: Int,
    val messageId: String,
    val senderId: String,
    val recipientId: String,
    val authorityGeneration: Long,
    val recipientKeyId: String,
    val expiresAt: Instant,
    val purpose: DeliveryPurpose,
    val permission: SharingPermission,
) {
    fun isValidAt(now: Instant): Boolean =
        version == VERSION && authorityGeneration >= 0 && expiresAt > now &&
            senderId != recipientId && listOf(messageId, senderId, recipientId).all(deviceIdFormat::matches) &&
            keyIdFormat.matches(recipientKeyId)

    fun associatedData(): ByteArray =
        PairingEncoding.encodeFields(
            listOf(
                "mirrorline/delivery/header",
                version.toString(),
                messageId,
                senderId,
                recipientId,
                authorityGeneration.toString(),
                recipientKeyId,
                expiresAt.toString(),
                purpose.wireName,
                permission.id,
            ).map(String::encodeToByteArray),
        )

    companion object {
        const val VERSION = 1
    }
}

class DeliveryEnvelope(
    val header: DeliveryHeader,
    val encapsulatedKey: ByteArray,
    val ciphertext: ByteArray,
    val signature: ByteArray,
) {
    companion object {
        const val MAX_PLAINTEXT_BYTES = MAX_CIPHERTEXT_BYTES - MIN_CIPHERTEXT_BYTES
    }

    fun isValidAt(now: Instant): Boolean =
        header.isValidAt(now) && encapsulatedKey.size == ENCAPSULATED_KEY_BYTES &&
            ciphertext.size in MIN_CIPHERTEXT_BYTES..MAX_CIPHERTEXT_BYTES && signature.size == SIGNATURE_BYTES

    fun signedBytes(): ByteArray =
        PairingEncoding.encodeFields(
            listOf(
                "mirrorline/delivery/signature".encodeToByteArray(),
                header.associatedData(),
                encapsulatedKey,
                ciphertext,
            ),
        )
}
