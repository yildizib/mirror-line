package io.github.yildizib.mirrorline

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import java.nio.charset.StandardCharsets
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

internal class AndroidCallNotifications(
    private val context: Context,
    private val foreground: () -> Boolean,
) {
    fun observe(
        scope: String,
        event: IncomingCallEvent,
    ) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val tag = UUID.nameUUIDFromBytes("$scope:${event.call}".toByteArray(StandardCharsets.UTF_8)).toString()
        if (event.state == IncomingCallState.Ringing) {
            if (!foreground()) post(manager, tag, event)
        } else {
            manager.cancel(tag, CALL_NOTIFICATION_ID)
        }
    }

    private fun post(
        manager: NotificationManager,
        tag: String,
        event: IncomingCallEvent,
    ) {
        val remaining = event.observedAt + 1.minutes - Clock.System.now()
        if (!remaining.isPositive() || !manager.areNotificationsEnabled() || !context.callNotificationsAllowed()) return
        val channel = NotificationChannel(CALL_CHANNEL, "MirrorLine calls", NotificationManager.IMPORTANCE_DEFAULT)
        try {
            manager.createNotificationChannel(channel)
            val notification =
                Notification
                    .Builder(context, CALL_CHANNEL)
                    .setSmallIcon(android.R.drawable.ic_menu_call)
                    .setContentTitle("Incoming call on a linked device")
                    .setVisibility(Notification.VISIBILITY_SECRET)
                    .setOnlyAlertOnce(true)
                    .setTimeoutAfter(remaining.inWholeMilliseconds)
                    .build()
            manager.notify(tag, CALL_NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Notification permission may be revoked after the check.
        }
    }
}

private fun Context.callNotificationsAllowed(): Boolean =
    Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

private const val CALL_CHANNEL = "mirrorline-mirrored-calls"
private const val CALL_NOTIFICATION_ID = 1
