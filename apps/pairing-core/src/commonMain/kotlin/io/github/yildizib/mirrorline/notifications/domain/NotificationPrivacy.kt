package io.github.yildizib.mirrorline.notifications.domain

enum class NotificationPrivacy {
    NewNotificationOnly,
    AppAndSender,
    AppSenderAndContent,
    ;

    fun preview(content: NotificationContent): NotificationPreview {
        if (this == NewNotificationOnly) return NotificationPreview()
        val latest = content.messages.lastOrNull()
        return NotificationPreview(
            app = content.appLabel,
            sender = latest?.sender,
            message = (latest?.body ?: content.title).takeIf { this == AppSenderAndContent },
        )
    }

    companion object {
        val Default = AppAndSender
    }
}

data class NotificationPreview(
    val app: String? = null,
    val sender: String? = null,
    val message: String? = null,
)
