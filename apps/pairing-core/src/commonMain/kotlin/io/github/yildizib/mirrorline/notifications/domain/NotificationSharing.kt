package io.github.yildizib.mirrorline.notifications.domain

import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent

/** Local grants are scoped to a verified link revision by the Source adapter. */
data class NotificationAppGrant(
    val view: Boolean = false,
    val reply: Boolean = false,
) {
    init {
        require(view || !reply)
    }
}

data class NotificationSharing(
    val consent: SourceConsent,
    val apps: Map<NotificationApp, NotificationAppGrant>,
) {
    fun canView(app: NotificationApp): Boolean {
        val permittedByLink = SharingPermission.ViewNotifications in consent.permissions
        return permittedByLink && apps[app]?.view == true
    }

    fun canReply(app: NotificationApp): Boolean {
        val permittedByLink = SharingPermission.ReplyToNotifications in consent.permissions
        return permittedByLink && canView(app) && apps[app]?.reply == true
    }
}
