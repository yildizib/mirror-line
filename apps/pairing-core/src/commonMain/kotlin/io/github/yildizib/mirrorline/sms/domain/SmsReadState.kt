package io.github.yildizib.mirrorline.sms.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose

private val smsReadId = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")

/** A read marker references the original Source receipt; it carries no SMS content. */
data class SmsReadState(
    val challengeId: String,
    val sourceId: String,
    val sourceMessageId: String,
) {
    init {
        require(listOf(challengeId, sourceId, sourceMessageId).all(smsReadId::matches))
    }

    fun matches(header: DeliveryHeader): Boolean =
        header.purpose == DeliveryPurpose.Event && header.permission == SmsPermission.View.sharingPermission
}
