package io.github.yildizib.mirrorline.sms.domain

import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import kotlin.time.Instant

private val activationIdFormat = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")

/** The Source assigns a new opaque activation ID when the SIM in a slot changes. */
data class SmsSim(
    val slot: Int,
    val activationId: String,
) {
    init {
        require(slot >= 0)
        require(activationIdFormat.matches(activationId))
    }
}

enum class SmsDirection { Incoming, Outgoing }

data class SmsConversationKey(
    val sourceId: String,
    val sim: SmsSim,
    val peerAddress: String,
)

data class SmsEvent(
    val version: Int,
    val sim: SmsSim,
    val peerAddress: String?,
    val direction: SmsDirection,
    val occurredAt: Instant,
    val body: String,
    /** The saved name and photo for [peerAddress] on the Source, when it shares them. */
    val contact: ContactCard? = null,
) {
    init {
        // The adapter supplies a normalized address, or the preserved original value.
        require(peerAddress == null || (peerAddress.isNotBlank() && peerAddress.none(Char::isISOControl)))
    }

    fun matches(header: DeliveryHeader): Boolean =
        version == VERSION &&
            header.purpose == DeliveryPurpose.Event &&
            header.permission == SmsPermission.View.sharingPermission

    fun conversationKey(header: DeliveryHeader): SmsConversationKey? =
        peerAddress?.takeIf { matches(header) }?.let { SmsConversationKey(header.senderId, sim, it) }

    companion object {
        const val VERSION = 1
    }
}
