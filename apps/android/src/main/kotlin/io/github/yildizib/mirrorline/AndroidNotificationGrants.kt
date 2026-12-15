package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationAppGrant
import java.util.UUID

internal data class NotificationGrantScope(
    val challenge: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
) {
    val key: String get() = "$challenge:$consentRevision:$lifecycleRevision"

    fun key(app: NotificationApp): String = "$key:${app.id}"
}

internal class AndroidNotificationGrants(
    private val context: Context,
) {
    private val preferences = context.getSharedPreferences("notification-app-grants", Context.MODE_PRIVATE)

    fun read(
        scope: NotificationGrantScope,
        app: NotificationApp,
    ): NotificationAppGrant =
        when (preferences.getInt(scope.key(app), NOT_GRANTED)) {
            VIEW_GRANTED -> NotificationAppGrant(view = true)
            REPLY_GRANTED -> NotificationAppGrant(view = true, reply = true)
            else -> NotificationAppGrant()
        }

    fun save(
        scope: NotificationGrantScope,
        app: NotificationApp,
        grant: NotificationAppGrant,
    ): Boolean {
        val key = scope.key(app)
        val editor = preferences.edit()
        val activation = "$key:activation"
        val previousActivation = preferences.getString(activation, null)
        if (grant.view && previousActivation == null) {
            editor.putString(activation, UUID.randomUUID().toString())
        }
        when {
            grant.reply -> editor.putInt(key, REPLY_GRANTED)
            grant.view -> editor.putInt(key, VIEW_GRANTED)
            else -> editor.remove(key).remove(activation)
        }
        val saved = editor.commit()
        if (saved && !grant.view && previousActivation != null) {
            protectNotification { AndroidNotificationOutbox(context).use { it.revoke(scope, previousActivation) } }
        }
        return saved
    }

    fun activation(
        scope: NotificationGrantScope,
        app: NotificationApp,
    ): String? = preferences.getString("${scope.key(app)}:activation", null)

    fun clear(): Boolean = preferences.edit().clear().commit()
}

private const val NOT_GRANTED = 0
private const val VIEW_GRANTED = 1
private const val REPLY_GRANTED = 2
