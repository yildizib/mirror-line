package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import java.security.MessageDigest
import java.time.Instant
import java.util.Base64
import kotlin.time.toKotlinInstant

private val smsPermissions = setOf(SharingPermission.ReplyToSms, SharingPermission.SendSms)
private val notificationPermissions = setOf(SharingPermission.ReplyToNotifications)

internal enum class LiveDeliveryChannel(
    val permissions: Set<SharingPermission>,
) {
    Sms(smsPermissions),
    Notifications(notificationPermissions),
}

private const val MAX_LIVE_ENVELOPE_SECONDS = 30L

internal data class LiveSmsStamp(
    val primary: RecipientKeyBinding,
    val source: RecipientKeyBinding,
    val consentRevision: Long,
    val lifecycleRevision: Long,
)

internal class LiveSmsPeer(
    val binding: RecipientKeyBinding,
    val signingKey: PairingPublicKey,
) {
    val recipientKeyId: String
        get() {
            val key = Base64.getUrlDecoder().decode(binding.publicKey)
            return MessageDigest.getInstance("SHA-256").digest(key).toHexString()
        }

    fun receives(header: DeliveryHeader): Boolean =
        header.recipientId == binding.device.deviceId && header.authorityGeneration == binding.device.generation &&
            header.recipientKeyId == recipientKeyId
}

internal class LiveSmsAuthority(
    private val primary: LiveSmsPeer,
    private val source: LiveSmsPeer,
    link: PairedSourceRow,
    channel: LiveDeliveryChannel,
) {
    private val validUntil = link.validUntil
    private val granted = channel.grantedBy(link.currentConsent().permissions)
    val canReceive: Boolean get() = granted.isNotEmpty()
    val stamp = LiveSmsStamp(primary.binding, source.binding, link.consentRevision, link.lifecycleRevision)

    fun accepts(
        wire: DeliveryEnvelopeWire,
        asSource: Boolean,
        now: Instant,
    ): Boolean {
        val envelope = wire.decode() ?: return false
        val (sender, recipient) = if (asSource) source to primary else primary to source
        val purpose = if (asSource) DeliveryPurpose.ActionResult else DeliveryPurpose.Action
        val header = envelope.header
        val deadline = minOf(validUntil, now.plusSeconds(MAX_LIVE_ENVELOPE_SECONDS))
        return envelope.isValidAt(now.toKotlinInstant()) && header.expiresAt <= deadline.toKotlinInstant() &&
            header.purpose == purpose && header.permission in granted &&
            header.senderId == sender.binding.device.deviceId && recipient.receives(header) &&
            sender.signingKey.verifies(envelope.signedBytes(), wire.signature)
    }
}

private fun LiveDeliveryChannel.grantedBy(grants: Set<SharingPermission>): Set<SharingPermission> =
    if (this == LiveDeliveryChannel.Notifications && SharingPermission.ViewNotifications !in grants) {
        emptySet()
    } else {
        grants.intersect(permissions)
    }
