package io.github.yildizib.mirrorline

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import java.security.GeneralSecurityException
import kotlin.time.Clock

internal const val SMS_NOTIFICATION_REPLY = "io.github.yildizib.mirrorline.SMS_NOTIFICATION_REPLY"
internal const val SMS_NOTIFICATION_STATUS = "io.github.yildizib.mirrorline.SMS_NOTIFICATION_STATUS"
internal const val SMS_NOTIFICATION_TEXT = "mirrorline-sms-reply"
private const val CHANNEL_ID = "mirrorline-mirrored-sms"
private const val NOTIFICATION_ID = 1

internal class AndroidSmsNotifications(
    private val context: Context,
) {
    private val tokens = AndroidSmsNotificationTokens()

    fun incoming(
        link: VerifiedDeliveryLink,
        id: String,
        event: SmsEvent,
        privacy: SmsPrivacy,
    ) {
        if (event.direction != SmsDirection.Incoming || !context.smsNotificationsAllowed()) return
        val token = SmsNotificationToken.create(link, id, Clock.System.now())
        val replyAllowed =
            privacy != SmsPrivacy.NewSmsOnly && event.peerAddress != null &&
                SmsPermission.Reply.sharingPermission in link.consent.permissions
        post(token, "New SMS", SMS_NOTIFICATION_REPLY.takeIf { replyAllowed })
    }

    fun post(
        token: SmsNotificationToken,
        title: String,
        action: String? = null,
    ) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!context.smsNotificationsAllowed() || manager == null || !manager.areNotificationsEnabled()) return
        val remaining = token.expiresAtMillis - Clock.System.now().toEpochMilliseconds()
        if (remaining <= 0) return
        val channel = NotificationChannel(CHANNEL_ID, "MirrorLine SMS", NotificationManager.IMPORTANCE_DEFAULT)
        manager.createNotificationChannel(channel)
        val notification =
            Notification
                .Builder(context, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_dialog_email)
                .setContentTitle(title)
                .setVisibility(Notification.VISIBILITY_SECRET)
                .setOnlyAlertOnce(true)
                .setTimeoutAfter(remaining)
        action?.let { notificationAction(token, it) }?.let(notification::addAction)
        try {
            manager.notify(token.operationId, NOTIFICATION_ID, notification.build())
        } catch (_: SecurityException) {
            // Android notification permission can be revoked between the check and publication.
        }
    }

    private fun notificationAction(
        token: SmsNotificationToken,
        action: String,
    ): Notification.Action? {
        val sealed =
            try {
                tokens.seal(token)
            } catch (_: GeneralSecurityException) {
                return null
            }
        val reply = action == SMS_NOTIFICATION_REPLY
        val intent =
            Intent(context, AndroidSmsNotificationReceiver::class.java)
                .setAction(action)
                .setData(
                    Uri
                        .Builder()
                        .scheme("mirrorline-sms")
                        .authority("notification")
                        .appendPath(sealed)
                        .build(),
                )
        val mutability =
            if (reply && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_MUTABLE
            } else if (reply) {
                0
            } else {
                PendingIntent.FLAG_IMMUTABLE
            }
        val pending = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_ONE_SHOT or mutability)
        val icon = Icon.createWithResource(context, android.R.drawable.ic_menu_send)
        return Notification.Action
            .Builder(icon, if (reply) "Reply" else "Check SMS status", pending)
            .apply {
                if (reply) addRemoteInput(RemoteInput.Builder(SMS_NOTIFICATION_TEXT).setLabel("SMS reply").build())
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setAuthenticationRequired(true)
            }.build()
    }
}

internal fun Context.smsNotificationsAllowed(): Boolean =
    Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
