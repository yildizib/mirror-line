package io.github.yildizib.mirrorline

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context

internal class AndroidDeviceStatusAlerts(
    context: Context,
) {
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val appContext = context.applicationContext

    fun lowBattery(sourceId: String) {
        if (!manager.areNotificationsEnabled()) return
        val channel = NotificationChannel(CHANNEL, "Source battery", NotificationManager.IMPORTANCE_DEFAULT)
        manager.createNotificationChannel(channel)
        val alert =
            Notification
                .Builder(appContext, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_dialog_alert)
                .setContentTitle("Source battery is low")
                .setVisibility(Notification.VISIBILITY_SECRET)
                .setAutoCancel(true)
                .build()
        manager.notify(sourceId, ALERT_ID, alert)
    }
}

private const val CHANNEL = "mirrorline-source-battery"
private const val ALERT_ID = 4
