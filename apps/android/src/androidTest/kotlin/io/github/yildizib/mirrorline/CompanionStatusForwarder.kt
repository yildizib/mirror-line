package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.io.encoding.Base64
import kotlin.time.Instant

internal data class FixturePrimary(
    val device: DeliveryDevice,
    val challenge: String,
    val sourceId: String,
    val sourceKey: String,
    val consent: SourceConsent,
)

internal data class VerifiedStatus(
    val envelope: DeliveryEnvelope,
    val payload: ByteArray,
)

/** This path uses locally provisioned Companion authority because enrollment is outside the fixture. */
internal class CompanionStatusForwarder(
    private val crypto: AndroidDeliveryCrypto,
    private val signing: PairingDeviceKeys,
    private val clock: () -> Instant,
) {
    suspend fun seal(
        event: VerifiedStatus,
        recipient: RecipientKeyBinding,
        consent: SourceConsent,
        grant: PermissionAuthority,
    ): DeliveryEnvelope? {
        val now = clock()
        val original = event.envelope.header
        val authorized = grant.role == DeviceRole.Companion && grant.permits(original.permission, consent, now)
        val currentGeneration = recipient.device.generation == original.authorityGeneration
        if (!authorized || !event.envelope.isValidAt(now) || !currentGeneration) {
            return null
        }
        val publicKey = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(recipient.publicKey)
        val outgoing =
            original.copy(
                senderId = original.recipientId,
                recipientId = recipient.device.deviceId,
                recipientKeyId = signing.digest(publicKey).toHexString(),
                expiresAt = minOf(original.expiresAt, grant.validUntil),
            )
        return crypto.seal(outgoing, publicKey, event.payload, now)
    }
}
