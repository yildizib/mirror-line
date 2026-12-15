package io.github.yildizib.mirrorline.notifications.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission

data class NotificationReply(
    val target: NotificationId,
    val revision: Long,
    val text: String,
    val version: Int = VERSION,
) {
    init {
        require(revision >= 0)
        require(text.isNotBlank() && text.length <= MAX_REPLY_LENGTH)
    }

    fun matches(header: DeliveryHeader): Boolean =
        version == VERSION && header.purpose == DeliveryPurpose.Action &&
            header.permission == SharingPermission.ReplyToNotifications && header.recipientId == target.sourceId

    fun targets(event: MirroredNotification): Boolean =
        event.notification == target && event.revision == revision && event.content?.canReply == true

    companion object {
        const val VERSION = 1
        const val MAX_REPLY_LENGTH = 2_048
    }
}

enum class NotificationReplyResult {
    Dispatched,
    Rejected,
    Offline,
    Uncertain,
}
