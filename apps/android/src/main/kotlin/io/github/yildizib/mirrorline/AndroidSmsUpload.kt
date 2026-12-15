package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import org.json.JSONObject
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

internal val smsQueueLifetime = 15.minutes

internal class AndroidSmsUpload(
    private val context: Context,
    private val outbox: AndroidSmsOutbox,
    private val crypto: AndroidDeliveryCrypto,
    private val keys: AndroidPairingKeys,
    private val queue: LocalDeliveryQueue,
) {
    suspend fun sync(link: VerifiedDeliveryLink): PairingResult<Int> =
        if (SmsPermission.View.sharingPermission in link.consent.permissions) {
            uploadPending(link)
        } else {
            PairingResult.Rejected
        }

    private suspend fun uploadPending(link: VerifiedDeliveryLink): PairingResult<Int> {
        val scope = SmsGrantScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
        var uploaded = 0
        for (item in outbox.pending(scope, Clock.System.now().toEpochMilliseconds())) {
            when (val result = upload(link, scope, item)) {
                is PairingResult.Success -> uploaded += result.value
                PairingResult.Unavailable, PairingResult.Rejected -> return result
            }
        }
        return PairingResult.Success(uploaded)
    }

    private suspend fun upload(
        link: VerifiedDeliveryLink,
        scope: SmsGrantScope,
        item: PendingSms,
    ): PairingResult<Int> {
        val envelope = if (eligible(scope, item)) persistedEnvelope(link, scope, item) else null
        return if (envelope != null && eligible(scope, item)) {
            when (queue.enqueue(link, envelope)) {
                is PairingResult.Success -> {
                    outbox.uploaded(scope.challenge, item.id)
                    PairingResult.Success(1)
                }

                PairingResult.Unavailable -> {
                    PairingResult.Unavailable
                }

                PairingResult.Rejected -> {
                    PairingResult.Rejected
                }
            }
        } else {
            PairingResult.Success(0)
        }
    }

    private suspend fun persistedEnvelope(
        link: VerifiedDeliveryLink,
        scope: SmsGrantScope,
        item: PendingSms,
    ): JSONObject? {
        val payload = outbox.payload(scope.challenge, item)
        val event = SmsEventJson.decodeStored(payload) ?: return null
        outbox.rememberReplyOrigin(scope, item.id, event)
        return item.envelope?.let(::JSONObject)
            ?: seal(link, item, payload).takeIf { outbox.seal(link.challengeId, item, it.toString()) }
    }

    private fun eligible(
        scope: SmsGrantScope,
        item: PendingSms,
    ): Boolean {
        val permission = context.checkSelfPermission(Manifest.permission.RECEIVE_SMS)
        if (permission != PackageManager.PERMISSION_GRANTED) return false
        val line = AndroidSmsSubscriptions(context).active().singleOrNull { it.slot == item.slot }
        val now = Clock.System.now().toEpochMilliseconds()
        return line != null && outbox.canUpload(scope, item, outbox.activate(line), now)
    }

    private suspend fun seal(
        link: VerifiedDeliveryLink,
        item: PendingSms,
        payload: ByteArray,
    ): JSONObject {
        val publicKey = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(link.peer.publicKey)
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                item.id,
                link.local.deviceId,
                link.peer.device.deviceId,
                link.local.generation,
                keys.digest(publicKey).toHexString(),
                Instant.fromEpochMilliseconds(item.expiresAtMillis),
                DeliveryPurpose.Event,
                SmsPermission.View.sharingPermission,
            )
        return crypto.seal(header, publicKey, payload, Clock.System.now()).toDeliveryJson()
    }
}
