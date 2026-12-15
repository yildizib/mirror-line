package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import org.json.JSONObject
import kotlin.io.encoding.Base64
import kotlin.time.Clock

internal class AndroidNotificationUpload(
    private val context: Context,
    private val keys: AndroidPairingKeys,
    private val crypto: AndroidDeliveryCrypto,
    private val queue: LocalDeliveryQueue,
) {
    suspend fun send(link: VerifiedDeliveryLink): PairingResult<Int> {
        if (SharingPermission.ViewNotifications !in link.consent.permissions) return PairingResult.Rejected
        val scope = NotificationGrantScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
        return AndroidNotificationOutbox(context).use { sendPending(link, scope, it) }
    }

    private suspend fun sendPending(
        link: VerifiedDeliveryLink,
        scope: NotificationGrantScope,
        outbox: AndroidNotificationOutbox,
    ): PairingResult<Int> {
        var count = 0
        for (item in outbox.pending(scope, Clock.System.now())) {
            when (val result = sendItem(link, scope, outbox, item)) {
                is PairingResult.Success -> count += result.value
                PairingResult.Rejected, PairingResult.Unavailable -> return result
            }
        }
        return PairingResult.Success(count)
    }

    private suspend fun sendItem(
        link: VerifiedDeliveryLink,
        scope: NotificationGrantScope,
        outbox: AndroidNotificationOutbox,
        item: PendingNotification,
    ): PairingResult<Int> {
        val envelope = item.envelope ?: seal(link, item).takeIf { outbox.saveEnvelope(item.id, it) }
        if (envelope == null || !eligible(scope, item)) {
            outbox.drop(item.id)
            return PairingResult.Success(0)
        }
        return when (queue.enqueue(link, JSONObject(envelope))) {
            is PairingResult.Success -> {
                outbox.drop(item.id)
                PairingResult.Success(1)
            }

            PairingResult.Rejected -> {
                PairingResult.Rejected
            }

            PairingResult.Unavailable -> {
                PairingResult.Unavailable
            }
        }
    }

    private fun eligible(
        scope: NotificationGrantScope,
        item: PendingNotification,
    ): Boolean {
        val app = item.event.notification.app
        val current = AndroidNotificationGrants(context).activation(scope, app)
        return current == item.grantActivation && item.expires > Clock.System.now()
    }

    private suspend fun seal(
        link: VerifiedDeliveryLink,
        item: PendingNotification,
    ): String {
        val peerKey = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(link.peer.publicKey)
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                item.id,
                link.local.deviceId,
                link.peer.device.deviceId,
                link.local.generation,
                keys.digest(peerKey).toHexString(),
                item.expires,
                DeliveryPurpose.Event,
                SharingPermission.ViewNotifications,
            )
        val payload = NotificationEventJson.encode(item.event)
        return crypto.seal(header, peerKey, payload, Clock.System.now()).toDeliveryJson().toString()
    }
}
