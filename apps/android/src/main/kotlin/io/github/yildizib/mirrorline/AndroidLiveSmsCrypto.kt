package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

internal data class LiveSmsLink(
    val delivery: VerifiedDeliveryLink,
    val validUntil: Instant,
) {
    fun scope(asSource: Boolean): SmsActionScope {
        val primary = if (asSource) delivery.peer.device else delivery.local
        val source = if (asSource) delivery.local else delivery.peer.device
        return SmsActionScope(delivery.challengeId, primary.deviceId, source.deviceId, delivery.local.generation)
    }

    fun permits(
        operation: SmsOperation,
        asSource: Boolean,
    ): Boolean {
        val granted = operation.permission.sharingPermission in delivery.consent.permissions
        return granted && operation.scope == scope(asSource)
    }
}

internal class AndroidLiveSmsCrypto(
    private val keys: PairingDeviceKeys,
    private val crypto: AndroidDeliveryCrypto,
    private val recipients: AndroidRecipientKeys,
) {
    suspend fun seal(
        link: LiveSmsLink,
        operation: SmsOperation,
        purpose: DeliveryPurpose,
        payload: ByteArray,
        now: Instant,
    ): DeliveryEnvelope? {
        val delivery = link.delivery
        val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(delivery.peer.publicKey)
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                UUID.randomUUID().toString(),
                delivery.local.deviceId,
                delivery.peer.device.deviceId,
                delivery.local.generation,
                keys.digest(key).toHexString(),
                minOf(now + 10.seconds, link.validUntil),
                purpose,
                operation.permission.sharingPermission,
            )
        return if (link.permits(operation, asSource = purpose == DeliveryPurpose.ActionResult) &&
            operation.matches(header, purpose, now) && payload.size <= DeliveryEnvelope.MAX_PLAINTEXT_BYTES
        ) {
            crypto.seal(header, key, payload, now)
        } else {
            null
        }
    }

    suspend fun open(
        link: LiveSmsLink,
        envelope: DeliveryEnvelope,
        now: Instant,
    ): ByteArray? {
        val delivery = link.delivery
        val header = envelope.header
        val fromPeer = header.senderId == delivery.peer.device.deviceId
        val currentGeneration = header.authorityGeneration == delivery.local.generation
        val toLocal = header.recipientId == delivery.local.deviceId && currentGeneration
        return if (fromPeer && toLocal && header.expiresAt <= link.validUntil) {
            crypto.open(envelope, delivery.peerSigningKey, recipients.key(delivery.local), now)
        } else {
            null
        }
    }
}
