package io.github.yildizib.mirrorline

import android.app.Notification
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteException
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedLiveActionLink
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceNotificationAccess
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import io.github.yildizib.mirrorline.notifications.domain.NotificationReply
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import io.github.yildizib.mirrorline.notifications.domain.NotificationSharing
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.security.GeneralSecurityException
import java.security.MessageDigest
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Instant

internal object NotificationCaptureSession {
    @Volatile var access: SourceNotificationAccess? = null

    @Volatile var listener: AndroidAppNotificationListener? = null
}

class AndroidAppNotificationListener : NotificationListenerService() {
    private val worker = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))

    override fun onListenerConnected() {
        NotificationCaptureSession.listener = this
    }

    override fun onListenerDisconnected() {
        if (NotificationCaptureSession.listener === this) NotificationCaptureSession.listener = null
    }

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
        onListenerDisconnected()
        worker.cancel()
        super.onDestroy()
    }

    internal suspend fun dispatchReply(
        link: VerifiedLiveActionLink,
        reply: NotificationReply,
        expiresAt: Instant,
    ): NotificationReplyResult {
        val expected = link.captureAccess()
        val target = withContext(Dispatchers.IO) { replyTarget(expected, reply) }
        val current = target?.let { replyAuthorized(expected, reply.target.app, it.activation) } == true
        return if (target != null && current && Clock.System.now() < expiresAt) {
            val active = getActiveNotifications(arrayOf(target.key))?.singleOrNull()
            val notification = active?.notification?.takeUnless { it.excludedFromMirroring() }
            val content = notification?.content(reply.target, appLabel(reply.target.app.id), canReply = true)
            if (content == target.content) {
                val action = notification.selectReplyAction(reply.target.app)
                action?.dispatch(this, reply.text) ?: NotificationReplyResult.Rejected
            } else {
                NotificationReplyResult.Rejected
            }
        } else {
            NotificationReplyResult.Rejected
        }
    }

    private fun replyTarget(
        access: SourceNotificationAccess,
        reply: NotificationReply,
    ): ActiveReplyTarget? {
        val scope = access.grantScope()
        val app = reply.target.app
        val activation = AndroidNotificationGrants(applicationContext).activation(scope, app)
        if (activation == null || !replyAuthorized(access, app, activation)) return null
        return AndroidNotificationOutbox(applicationContext).use { store ->
            val candidates = activeNotifications.orEmpty().filter { it.packageName == app.id }
            candidates.firstNotNullOfOrNull { status ->
                val event = store.activeReplySnapshot(scope, activation, status.key.platformKeyHash())
                if (event != null && reply.targets(event)) {
                    ActiveReplyTarget(status.key, activation, checkNotNull(event.content))
                } else {
                    null
                }
            }
        }
    }

    private fun replyAuthorized(
        access: SourceNotificationAccess,
        app: NotificationApp,
        activation: String,
    ): Boolean {
        val grants = AndroidNotificationGrants(applicationContext)
        val scope = access.grantScope()
        val grantCurrent = grants.activation(scope, app) == activation
        return NotificationCaptureSession.listener === this && NotificationCaptureSession.access == access &&
            smsDeviceUnlocked() && Clock.System.now() < access.validUntil && grantCurrent &&
            NotificationSharing(access.consent, mapOf(app to grants.read(scope, app))).canReply(app)
    }

    private fun observe(
        status: StatusBarNotification,
        operation: (AndroidNotificationOutbox, NotificationCapture, () -> Boolean, () -> NotificationSharing) -> Unit,
    ) {
        val access = NotificationCaptureSession.access ?: return
        worker.launch {
            if (NotificationCaptureSession.access != access) return@launch
            val app = runCatching { NotificationApp(status.packageName) }.getOrNull() ?: return@launch
            val scope = access.grantScope()
            val grants = AndroidNotificationGrants(applicationContext)
            val activation = grants.activation(scope, app) ?: return@launch
            val sharing = { NotificationSharing(access.consent, mapOf(app to grants.read(scope, app))) }
            val now = Clock.System.now()
            if (!sharing().canView(app) || now >= access.validUntil) return@launch
            val hash = status.key.platformKeyHash()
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

private data class ActiveReplyTarget(
    val key: String,
    val activation: String,
    val content: NotificationContent,
)

private fun String.platformKeyHash(): String {
    val digest = MessageDigest.getInstance("SHA-256")
    return digest.digest(encodeToByteArray()).toHexString()
}

private fun VerifiedLiveActionLink.captureAccess(): SourceNotificationAccess =
    SourceNotificationAccess(
        delivery.challengeId,
        delivery.local.deviceId,
        delivery.consent,
        delivery.lifecycleRevision,
        validUntil,
    )

private fun SourceNotificationAccess.grantScope(): NotificationGrantScope =
    NotificationGrantScope(challenge, consent.revision, lifecycleRevision)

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
    val details = mirroredMessages(id)
    val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
    val body = (bigText ?: extras.getCharSequence(Notification.EXTRA_TEXT)).body()
    val text =
        details.ifEmpty {
            listOfNotNull(body?.let { NotificationMessage(messageId(id, "summary"), null, it) })
        }
    val replyAvailable = canReply && selectReplyAction(id.app) != null
    return NotificationContent(label.ifBlank { id.app.id }, conversation, title, text, replyAvailable)
}

/** The last messages of a messaging-style notification, as the Source mirrors them. */
@Suppress("DEPRECATION") // The legacy Bundle overload also supports Android API 26–32.
internal fun Notification.mirroredMessages(id: NotificationId): List<NotificationMessage> {
    val messages =
        extras
            .getParcelableArray(Notification.EXTRA_MESSAGES)
            ?.let(Notification.MessagingStyle.Message::getMessagesFromBundleArray)
            .orEmpty()
    return messages.takeLast(MESSAGE_LIMIT).mapNotNull { message -> message.mirrored(id) }.distinctBy { it.id }
}

@Suppress("DEPRECATION") // Older Android versions expose sender as text.
private fun Notification.MessagingStyle.Message.mirrored(id: NotificationId): NotificationMessage? {
    val author = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) senderPerson?.name else sender
    val text = text.body() ?: return null
    val name = author.label()
    return NotificationMessage(messageId(id, "$timestamp:$name:$text"), name, text)
}

private fun Notification.selectReplyAction(app: NotificationApp): ReplyAction? =
    actions.orEmpty().firstNotNullOfOrNull { action ->
        val intent = action.actionIntent?.takeIf { it.creatorPackage == app.id }
        val input = action.remoteInputs.orEmpty().singleOrNull { it.allowFreeFormInput }
        if (intent != null && input != null) ReplyAction(intent, input) else null
    }

private data class ReplyAction(
    val intent: PendingIntent,
    val input: RemoteInput,
) {
    fun dispatch(
        context: Context,
        text: String,
    ): NotificationReplyResult {
        val fill = Intent()
        val results = Bundle().apply { putCharSequence(input.resultKey, text) }
        RemoteInput.addResultsToIntent(arrayOf(input), fill, results)
        return try {
            intent.send(context, 0, fill)
            NotificationReplyResult.Dispatched
        } catch (_: PendingIntent.CanceledException) {
            NotificationReplyResult.Rejected
        }
    }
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
    } catch (_: PairingStorageException) {
        Log.w("MirrorLineNotifications", "Could not read protected notification storage.")
    }
}

private const val LABEL_LIMIT = 256
private const val BODY_LIMIT = 2_048
private const val MESSAGE_LIMIT = 12
