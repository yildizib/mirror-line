package io.github.yildizib.mirrorline

import android.app.Notification
import android.database.sqlite.SQLiteException
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceNotificationAccess
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import io.github.yildizib.mirrorline.notifications.domain.NotificationSharing
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.security.GeneralSecurityException
import java.security.MessageDigest
import java.util.UUID
import kotlin.time.Clock

internal object NotificationCaptureSession {
    @Volatile var access: SourceNotificationAccess? = null
}

class AndroidAppNotificationListener : NotificationListenerService() {
    private val worker = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))

    override fun onNotificationPosted(status: StatusBarNotification) {
        if (status.notification.excludedFromMirroring()) {
            onNotificationRemoved(status)
            return
        }
        observe(status) { store, capture, authorized, sharing ->
            store.post(capture, authorized) { id ->
                status.notification.content(id, appLabel(status.packageName), sharing().canReply(id.app))
            }
        }
    }

    override fun onNotificationRemoved(status: StatusBarNotification) {
        observe(status) { store, capture, authorized, _ -> store.remove(capture, authorized) }
    }

    override fun onDestroy() {
        worker.cancel()
        super.onDestroy()
    }

    private fun observe(
        status: StatusBarNotification,
        operation: (AndroidNotificationOutbox, NotificationCapture, () -> Boolean, () -> NotificationSharing) -> Unit,
    ) {
        val access = NotificationCaptureSession.access ?: return
        worker.launch {
            if (NotificationCaptureSession.access != access) return@launch
            val app = runCatching { NotificationApp(status.packageName) }.getOrNull() ?: return@launch
            val scope = NotificationGrantScope(access.challenge, access.consent.revision, access.lifecycleRevision)
            val grants = AndroidNotificationGrants(applicationContext)
            val activation = grants.activation(scope, app) ?: return@launch
            val sharing = { NotificationSharing(access.consent, mapOf(app to grants.read(scope, app))) }
            val now = Clock.System.now()
            if (!sharing().canView(app) || now >= access.validUntil) return@launch
            val hash = MessageDigest.getInstance("SHA-256").digest(status.key.encodeToByteArray()).toHexString()
            val expires = minOf(now + smsQueueLifetime, access.validUntil)
            val capture = NotificationCapture(scope, access.sourceId, app, hash, activation, expires, access.validUntil)
            val authorized = {
                NotificationCaptureSession.access == access && grants.activation(scope, app) == activation &&
                    Clock.System.now() < expires
            }
            protectNotification {
                AndroidNotificationOutbox(applicationContext).use { operation(it, capture, authorized, sharing) }
            }
        }
    }

    @Suppress("DEPRECATION") // Android API 26–32 use the integer overload.
    private fun appLabel(app: String): String =
        try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(app, 0)).toString().take(LABEL_LIMIT)
        } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
            app
        }
}

private fun Notification.excludedFromMirroring(): Boolean =
    flags and (Notification.FLAG_ONGOING_EVENT or Notification.FLAG_GROUP_SUMMARY) != 0 ||
        category == Notification.CATEGORY_SERVICE || category == Notification.CATEGORY_TRANSPORT ||
        extras.getString(Notification.EXTRA_TEMPLATE) == Notification.MediaStyle::class.java.name ||
        extras.getInt(Notification.EXTRA_PROGRESS_MAX) > 0 ||
        extras.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE)

@Suppress("DEPRECATION") // The legacy Bundle overload also supports Android API 26–32.
private fun Notification.content(id: NotificationId, label: String, canReply: Boolean): NotificationContent {
    val title = extras.getCharSequence(Notification.EXTRA_TITLE).label()
    val conversation = (shortcutId ?: extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE) ?: group).label()
    val messages =
        extras
            .getParcelableArray(Notification.EXTRA_MESSAGES)
            ?.let(Notification.MessagingStyle.Message::getMessagesFromBundleArray)
            .orEmpty()
    val details = messages.takeLast(MESSAGE_LIMIT).mapNotNull { message -> message.mirrored(id) }.distinctBy { it.id }
    val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
    val body = (bigText ?: extras.getCharSequence(Notification.EXTRA_TEXT)).body()
    val text =
        details.ifEmpty {
            listOfNotNull(body?.let { NotificationMessage(messageId(id, "summary"), null, it) })
        }
    return NotificationContent(label.ifBlank { id.app.id }, conversation, title, text, canReply && hasReply())
}

@Suppress("DEPRECATION") // Older Android versions expose sender as text.
private fun Notification.MessagingStyle.Message.mirrored(id: NotificationId): NotificationMessage? {
    val author = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) senderPerson?.name else sender
    val text = text.body() ?: return null
    val name = author.label()
    return NotificationMessage(messageId(id, "$timestamp:$name:$text"), name, text)
}

private fun Notification.hasReply(): Boolean =
    actions.orEmpty().any { action ->
        action.actionIntent != null && action.remoteInputs.orEmpty().any { input -> input.allowFreeFormInput }
    }

private fun messageId(
    id: NotificationId,
    input: String,
): String = UUID.nameUUIDFromBytes("${id.instance}:$input".encodeToByteArray()).toString()

private fun CharSequence?.label(): String? = this?.take(LABEL_LIMIT)?.toString()?.takeIf(String::isNotBlank)

private fun CharSequence?.body(): String? = this?.take(BODY_LIMIT)?.toString()?.takeIf(String::isNotBlank)

internal fun protectNotification(capture: () -> Unit) {
    try {
        capture()
    } catch (_: SQLiteException) {
        Log.w("MirrorLineNotifications", "Could not persist a protected notification event.")
    } catch (_: GeneralSecurityException) {
        Log.w("MirrorLineNotifications", "Could not protect a notification event.")
    }
}

private const val LABEL_LIMIT = 256
private const val BODY_LIMIT = 2_048
private const val MESSAGE_LIMIT = 12
