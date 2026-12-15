package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import org.json.JSONObject
import kotlin.io.encoding.Base64
import kotlin.time.Instant

private val deliveryEncoding = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT)

internal fun DeliveryEnvelope.toDeliveryJson(): JSONObject =
    JSONObject()
        .put("version", header.version)
        .put("messageId", header.messageId)
        .put("senderId", header.senderId)
        .put("recipientId", header.recipientId)
        .put("authorityGeneration", header.authorityGeneration)
        .put("recipientKeyId", header.recipientKeyId)
        .put("expiresAt", header.expiresAt.toString())
        .put("purpose", header.purpose.wireName)
        .put("permission", header.permission.id)
        .put("encapsulatedKey", deliveryEncoding.encode(encapsulatedKey))
        .put("ciphertext", deliveryEncoding.encode(ciphertext))
        .put("signature", deliveryEncoding.encode(signature))

internal fun JSONObject.deliveryEnvelope(): DeliveryEnvelope {
    val header =
        DeliveryHeader(
            getInt("version"),
            getString("messageId"),
            getString("senderId"),
            getString("recipientId"),
            getLong("authorityGeneration"),
            getString("recipientKeyId"),
            Instant.parse(getString("expiresAt")),
            DeliveryPurpose.entries.first { it.wireName == getString("purpose") },
            SharingPermission.entries.first { it.id == getString("permission") },
        )
    return DeliveryEnvelope(
        header,
        deliveryEncoding.decode(getString("encapsulatedKey")),
        deliveryEncoding.decode(getString("ciphertext")),
        deliveryEncoding.decode(getString("signature")),
    )
}
