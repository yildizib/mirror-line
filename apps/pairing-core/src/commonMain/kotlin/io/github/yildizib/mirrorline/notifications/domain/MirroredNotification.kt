package io.github.yildizib.mirrorline.notifications.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.time.Instant

private val opaqueId = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")
private val packageName = Regex("[A-Za-z][A-Za-z0-9_]*(?:\\.[A-Za-z][A-Za-z0-9_]*)*")

data class NotificationApp(
    val id: String,
) {
    init {
        require(id.length <= MAX_PACKAGE_LENGTH && packageName.matches(id))
    }
}

/** Source-issued identity for one active incarnation. Platform keys stay on Source. */
data class NotificationId(
    val sourceId: String,
    val app: NotificationApp,
    val instance: String,
) {
    init {
        require(opaqueId.matches(sourceId) && opaqueId.matches(instance))
    }
}

data class NotificationMessage(
    val id: String,
    val sender: String?,
    val body: String,
) {
    init {
        require(opaqueId.matches(id))
        require(sender == null || (sender.isNotBlank() && sender.length <= MAX_LABEL_LENGTH))
        require(body.isNotBlank() && body.length <= MAX_BODY_LENGTH)
    }
}

data class NotificationContent(
    val appLabel: String,
    val conversation: String?,
    val title: String?,
    val messages: List<NotificationMessage>,
    val canReply: Boolean,
) {
    init {
        require(appLabel.isNotBlank() && appLabel.length <= MAX_LABEL_LENGTH)
        require(conversation == null || (conversation.isNotBlank() && conversation.length <= MAX_LABEL_LENGTH))
        require(title == null || (title.isNotBlank() && title.length <= MAX_LABEL_LENGTH))
        require(messages.size <= MAX_MESSAGES && messages.distinctBy { it.id }.size == messages.size)
    }
}

/** A null content value marks Source removal, ending alert and reply eligibility. */
data class MirroredNotification(
    val notification: NotificationId,
    val revision: Long,
    val observedAt: Instant,
    val content: NotificationContent?,
    val version: Int = VERSION,
) {
    init {
        require(revision >= 0)
    }

    fun matches(header: DeliveryHeader): Boolean =
        version == VERSION && header.purpose == DeliveryPurpose.Event &&
            header.permission == SharingPermission.ViewNotifications && header.senderId == notification.sourceId

    fun advances(previous: MirroredNotification): Boolean =
        version == VERSION && notification == previous.notification &&
            previous.content != null && revision > previous.revision

    companion object {
        const val VERSION = 1
    }
}

private const val MAX_PACKAGE_LENGTH = 255
private const val MAX_LABEL_LENGTH = 256
private const val MAX_BODY_LENGTH = 2_048
private const val MAX_MESSAGES = 12
