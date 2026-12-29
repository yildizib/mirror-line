package io.github.yildizib.mirrorline

import android.app.Notification
import androidx.core.app.NotificationCompat
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage

/** The last messages of a messaging-style notification, as the Source mirrors them. */
internal fun Notification.mirroredMessages(id: NotificationId): List<NotificationMessage> {
    val messages =
        try {
            NotificationCompat.MessagingStyle
                .extractMessagingStyleFromNotification(this)
                ?.messages
                .orEmpty()
        } catch (_: RuntimeException) {
            // Another app controls this data; malformed messages must not stop the Source.
            emptyList()
        }
    return messages.takeLast(MESSAGE_LIMIT).mapNotNull { message -> message.mirrored(id) }.distinctBy { it.id }
}

private fun NotificationCompat.MessagingStyle.Message.mirrored(id: NotificationId): NotificationMessage? {
    val text = text.body() ?: return null
    val name = person?.name.label()
    return NotificationMessage(messageId(id, "$timestamp:$name:$text"), name, text)
}

private const val MESSAGE_LIMIT = 12
