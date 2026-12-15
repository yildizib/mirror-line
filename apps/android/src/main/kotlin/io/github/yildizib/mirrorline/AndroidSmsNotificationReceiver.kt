package io.github.yildizib.mirrorline

import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteException
import android.util.Log
import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryDeliveryVerification
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.presentation.VerifiedPrimarySmsTransport
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.security.GeneralSecurityException
import kotlin.time.Clock
import kotlin.time.Duration.Companion.seconds

internal class AndroidSmsNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val action = intent.action?.takeIf { it == SMS_NOTIFICATION_REPLY || it == SMS_NOTIFICATION_STATUS }
        val sealed = intent.data?.lastPathSegment
        if (action == null || sealed == null || !context.smsDeviceUnlocked()) return
        val text = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(SMS_NOTIFICATION_TEXT)?.toString()
        val result = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                AndroidSmsNotificationReply(context).handle(action, sealed, text)
            } finally {
                result.finish()
            }
        }
    }
}

private class AndroidSmsNotificationReply(
    private val context: Context,
) {
    private val notifications = AndroidSmsNotifications(context)

    suspend fun handle(
        action: String,
        sealed: String,
        text: String?,
    ) {
        val reply = text.takeIf { action == SMS_NOTIFICATION_REPLY }
        val attempt = notificationAttempt(sealed, action, reply) ?: return
        if (!context.smsDeviceUnlocked()) return
        try {
            val handled = withTimeoutOrNull(7.seconds) { exchange(attempt, reply) }
            if (handled == null) {
                notifications.post(attempt, "SMS status unavailable", SMS_NOTIFICATION_STATUS)
            }
        } catch (_: PairingStorageException) {
            Log.w("MirrorLineSms", "Could not access protected SMS data for a notification action.")
        } catch (_: SessionStorageException) {
            Log.w("MirrorLineSms", "Could not access the Primary session for a notification action.")
        } catch (_: GeneralSecurityException) {
            Log.w("MirrorLineSms", "Could not verify protected notification action data.")
        } catch (_: SQLiteException) {
            Log.w("MirrorLineSms", "Could not read the SMS receipt for a notification action.")
        }
    }

    private suspend fun exchange(
        token: SmsNotificationToken,
        text: String?,
    ) {
        val route = verifyRoute(token) ?: return
        val draft = replyDraft(token, route.scope)
        currentCoroutineContext().ensureActive()
        if (draft != null && token.validAt(Clock.System.now()) && context.smsDeviceUnlocked()) {
            val result = request(route.transport, token, draft, text)
            publish(token, draft, result)
        }
    }

    private suspend fun verifyRoute(token: SmsNotificationToken): NotificationSmsRoute? {
        val session = AndroidSessionStore(context).read() ?: return null
        val keys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(keys)
        val recipients = AndroidRecipientKeys(context, keys, crypto)
        val verification = PrimaryDeliveryVerification(LocalPairingApi(keys), keys, LocalDeliveryKeys(recipients))
        val verified = verification.smsLink(session.accessToken, token.challenge, SmsPermission.Reply)
        val liveCrypto = AndroidLiveSmsCrypto(keys, crypto, recipients)
        return verified?.takeIf { token.matches(it.delivery) }?.let {
            val scope = SmsHistoryScope(it.delivery.local, token.challenge, it.delivery.peer.device.deviceId)
            NotificationSmsRoute(scope, liveCrypto.primaryTransport(it.delivery, it.validUntil, context))
        }
    }

    private fun replyDraft(
        token: SmsNotificationToken,
        scope: SmsHistoryScope,
    ): SmsDraftKey? =
        AndroidSmsInbox(context).use { inbox ->
            val event = inbox.receipt(scope, token.messageId)?.event?.takeIf { it.direction == SmsDirection.Incoming }
            val address = event?.peerAddress
            if (event != null && address != null && inbox.privacy() != SmsPrivacy.NewSmsOnly) {
                SmsDraftKey(scope, SmsConversationKey(scope.sourceId, event.sim, address))
            } else {
                null
            }
        }

    private suspend fun request(
        transport: VerifiedPrimarySmsTransport,
        token: SmsNotificationToken,
        draft: SmsDraftKey,
        text: String?,
    ): SmsActionResult {
        val operation = SmsOperation(transport.scope, token.operationId, SmsPermission.Reply)
        return if (text == null) {
            transport.actions.recover(operation)
        } else {
            val reply = SmsAction(operation, draft.conversation.sim, SmsDestination.Reply(token.messageId), text)
            transport.actions.submit(reply)
        }
    }

    private suspend fun publish(
        token: SmsNotificationToken,
        draft: SmsDraftKey,
        result: SmsActionResult,
    ) {
        val status = (result as? SmsActionResult.Reported)?.status
        val needsStatus = status in listOf(null, SmsActionStatus.Pending, SmsActionStatus.Uncertain)
        if (status == SmsActionStatus.Sent) {
            token.confirmedTextDigest?.let { AndroidSmsDraftStore(context).clearIfDigestMatches(draft, it) }
        }
        notifications.post(token, result.notificationTitle(status), SMS_NOTIFICATION_STATUS.takeIf { needsStatus })
    }
}

private class NotificationSmsRoute(
    val scope: SmsHistoryScope,
    val transport: VerifiedPrimarySmsTransport,
)

private fun notificationAttempt(
    sealed: String,
    action: String,
    text: String?,
): SmsNotificationToken? {
    val token = AndroidSmsNotificationTokens().open(sealed, Clock.System.now()) ?: return null
    return if (action == SMS_NOTIFICATION_REPLY) {
        text
            ?.takeIf { token.confirmedTextDigest == null && validReply(it) }
            ?.let { token.copy(confirmedTextDigest = it.smsDraftDigest()) }
    } else {
        token.takeIf { it.confirmedTextDigest != null }
    }
}

private fun SmsActionResult.notificationTitle(status: SmsActionStatus?): String =
    when {
        status == SmsActionStatus.Sent -> "SMS reply sent"
        status == SmsActionStatus.Failed -> "SMS reply failed"
        status == SmsActionStatus.Rejected -> "SMS reply rejected"
        status == SmsActionStatus.Unknown -> "Source has no record of this reply"
        this == SmsActionResult.Offline -> "Source is offline"
        else -> "SMS reply confirmation pending"
    }

private fun validReply(text: String?): Boolean =
    !text.isNullOrEmpty() && text.encodeToByteArray().size <= DeliveryEnvelope.MAX_PLAINTEXT_BYTES
