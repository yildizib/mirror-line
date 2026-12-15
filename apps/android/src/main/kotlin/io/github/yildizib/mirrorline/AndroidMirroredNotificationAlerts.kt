package io.github.yildizib.mirrorline

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import kotlin.time.Clock

internal class AndroidMirroredNotificationAlerts(
    private val context: Context,
    private val history: AndroidNotificationHistory,
) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    fun apply(
        scope: String,
        event: MirroredNotification,
    ) {
        val content = event.content
        if (content == null) {
            clear(scope, event.notification)
            return
        }
        val preferences = history.preferences()
        val lifetime = event.observedAt - preferences.retention.cutoff(Clock.System.now())
        if (lifetime.inWholeMilliseconds <= 0 || !manager.areNotificationsEnabled() ||
            history.dismissed(scope, event.notification)
        ) {
            return
        }
        val channel = NotificationChannel(CHANNEL, "Mirrored notifications", NotificationManager.IMPORTANCE_DEFAULT)
        manager.createNotificationChannel(channel)
        val preview = preferences.privacy.preview(content)
        val alert =
            Notification
                .Builder(context, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle(preview.app ?: "New mirrored notification")
                .setContentText(listOfNotNull(preview.sender, preview.message).joinToString(" · ").ifEmpty { null })
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setOnlyAlertOnce(true)
                .setTimeoutAfter(lifetime.inWholeMilliseconds)
                .setDeleteIntent(dismissIntent(scope, event))
                .build()
        manager.notify(alertTag(scope, event.notification), ALERT_ID, alert)
    }

    fun clear(
        scope: String,
        id: NotificationId,
    ) {
        manager.cancel(alertTag(scope, id), ALERT_ID)
    }

    fun clearAll() {
        val alerts = manager.activeNotifications.filter { it.notification.channelId == CHANNEL }
        alerts.forEach { manager.cancel(it.tag, it.id) }
    }

    private fun dismissIntent(
        scope: String,
        event: MirroredNotification,
    ): PendingIntent {
        val id = event.notification
        val intent =
            Intent(context, AndroidMirroredNotificationDismissReceiver::class.java)
                .setData(Uri.parse("mirrorline-notification-dismiss:${alertTag(scope, id)}:${event.revision}"))
                .putExtra("scope", scope)
                .putExtra("source", id.sourceId)
                .putExtra("app", id.app.id)
                .putExtra("instance", id.instance)
                .putExtra("revision", event.revision)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT
        return PendingIntent.getBroadcast(context, 0, intent, flags)
    }
}

class AndroidMirroredNotificationDismissReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val scope = intent.getStringExtra("scope") ?: return
        val id = intent.notificationId() ?: return
        val revision = intent.getLongExtra("revision", -1)
        val pending = goAsync()
        dismissNotificationExecutor.execute {
            try {
                protectNotification { AndroidNotificationHistory(context).use { it.dismiss(scope, id, revision) } }
            } finally {
                pending.finish()
            }
        }
    }
}

private fun Intent.notificationId(): NotificationId? =
    runCatching {
        val source = requireNotNull(getStringExtra("source"))
        val app = requireNotNull(getStringExtra("app"))
        val instance = requireNotNull(getStringExtra("instance"))
        NotificationId(source, NotificationApp(app), instance)
    }.getOrNull()

private fun alertTag(
    scope: String,
    id: NotificationId,
): String =
    java.security.MessageDigest
        .getInstance("SHA-256")
        .digest("$scope:${id.sourceId}:${id.app.id}:${id.instance}".encodeToByteArray())
        .toHexString()

private val dismissNotificationExecutor =
    java.util.concurrent.Executors
        .newSingleThreadExecutor()
private const val CHANNEL = "mirrorline-mirrored-notifications"
private const val ALERT_ID = 3
