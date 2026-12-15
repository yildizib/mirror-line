package io.github.yildizib.mirrorline

import android.content.Context
import android.database.sqlite.SQLiteException
import android.util.Log
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedLiveActionLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationReply
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.security.GeneralSecurityException
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.seconds

internal class AndroidNotificationReplyTransport(
    private val context: Context,
    private val keys: PairingDeviceKeys,
    private val crypto: AndroidDeliveryCrypto,
    private val recipients: AndroidRecipientKeys,
    private val links: AndroidSourceSmsLinks,
    private val http: LocalLiveSmsHttp = LocalLiveSmsHttp(LiveDeliveryChannel.Notifications),
) {
    suspend fun send(
        link: VerifiedLiveActionLink,
        reply: NotificationReply,
    ): NotificationReplyResult =
        withContext(Dispatchers.IO) {
            if (!context.smsDeviceUnlocked() || !link.allowsNotificationReply()) {
                return@withContext NotificationReplyResult.Rejected
            }
            safely(NotificationReplyResult.Uncertain) {
                val id = UUID.randomUUID().toString()
                val action = seal(link, id, DeliveryPurpose.Action, reply.encode())
                when (val response = http.exchange(link.delivery, action)) {
                    LiveSmsResponse.Offline -> NotificationReplyResult.Offline
                    LiveSmsResponse.Unavailable -> NotificationReplyResult.Uncertain
                    is LiveSmsResponse.Report -> result(link, id, response.envelope)
                }
            }
        }

    suspend fun listen(challenge: String) {
        var link: VerifiedLiveActionLink? = null
        while (currentCoroutineContext().isActive) {
            val current = link ?: safely(null) { links.resolveLive(challenge, LiveDeliveryChannel.Notifications) }
            link = current?.let { verified -> safely(null) { poll(verified) } }
            if (link == null) {
                delay(2.seconds)
            }
        }
    }

    private suspend fun poll(link: VerifiedLiveActionLink): VerifiedLiveActionLink? =
        when (val response = http.receive(link.delivery)) {
            is LiveSmsReceive.Request -> {
                handle(link, response)
                link
            }

            LiveSmsReceive.Idle -> {
                link
            }

            LiveSmsReceive.Unavailable -> {
                null
            }
        }

    private suspend fun handle(
        received: VerifiedLiveActionLink,
        request: LiveSmsReceive.Request,
    ) = withContext(Dispatchers.IO) {
        val link = links.resolveLive(received.delivery.challengeId, LiveDeliveryChannel.Notifications)
        if (link == null || link != received || !link.allowsNotificationReply()) return@withContext
        val envelope = request.envelope
        val reply = open(link, envelope, DeliveryPurpose.Action)?.decodeReply()
        if (reply?.matches(envelope.header) != true) return@withContext
        val id = envelope.header.messageId
        val fingerprint = keys.digest(envelope.signedBytes()).toHexString()
        val outcome =
            AndroidNotificationReplyJournal(context).use { journal ->
                val previous = journal.claim(link.delivery.storageScope, id, fingerprint)
                previous ?: dispatch(link, envelope, reply).also { journal.finish(link.delivery.storageScope, id, it) }
            }
        val result = seal(link, id, DeliveryPurpose.ActionResult, outcome.name.encodeToByteArray())
        http.report(link.delivery, request.exchange, result)
    }

    private suspend fun dispatch(
        link: VerifiedLiveActionLink,
        envelope: DeliveryEnvelope,
        reply: NotificationReply,
    ): NotificationReplyResult =
        withContext(Dispatchers.Main.immediate) {
            val listener = NotificationCaptureSession.listener
            if (listener == null || !envelope.isValidAt(Clock.System.now())) {
                NotificationReplyResult.Rejected
            } else {
                listener.dispatchReply(link, reply, envelope.header.expiresAt)
            }
        }

    private suspend fun result(
        link: VerifiedLiveActionLink,
        id: String,
        envelope: DeliveryEnvelope,
    ): NotificationReplyResult {
        if (envelope.header.messageId != id) return NotificationReplyResult.Uncertain
        val result = open(link, envelope, DeliveryPurpose.ActionResult)?.decodeToString()
        val status = NotificationReplyResult.entries.firstOrNull { it.name == result }
        return status?.takeUnless { it == NotificationReplyResult.Offline } ?: NotificationReplyResult.Uncertain
    }

    private suspend fun seal(
        link: VerifiedLiveActionLink,
        id: String,
        purpose: DeliveryPurpose,
        payload: ByteArray,
    ): DeliveryEnvelope {
        val delivery = link.delivery
        val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(delivery.peer.publicKey)
        val now = Clock.System.now()
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                id,
                delivery.local.deviceId,
                delivery.peer.device.deviceId,
                delivery.local.generation,
                keys.digest(key).toHexString(),
                minOf(now + 10.seconds, link.validUntil),
                purpose,
                SharingPermission.ReplyToNotifications,
            )
        return crypto.seal(header, key, payload, now)
    }

    private suspend fun open(
        link: VerifiedLiveActionLink,
        envelope: DeliveryEnvelope,
        purpose: DeliveryPurpose,
    ): ByteArray? {
        val delivery = link.delivery
        val header = envelope.header
        val expectedPurpose = header.purpose == purpose && header.permission == SharingPermission.ReplyToNotifications
        val fromPeer = header.senderId == delivery.peer.device.deviceId
        val toLocal = header.recipientId == delivery.local.deviceId
        val validDeadline = header.expiresAt <= link.validUntil
        val currentAuthority = header.authorityGeneration == delivery.local.generation && validDeadline
        val expectedPeers = fromPeer && toLocal
        if (!expectedPurpose || !expectedPeers || !currentAuthority) return null
        return crypto.open(envelope, delivery.peerSigningKey, recipients.key(delivery.local), Clock.System.now())
    }
}

private suspend fun <T> safely(
    fallback: T,
    block: suspend () -> T,
): T =
    try {
        block()
    } catch (_: PairingStorageException) {
        Log.w("MirrorLineNotifications", "Could not verify the live notification link.")
        fallback
    } catch (_: SQLiteException) {
        Log.w("MirrorLineNotifications", "Could not read protected reply state.")
        fallback
    } catch (_: GeneralSecurityException) {
        Log.w("MirrorLineNotifications", "Could not authenticate the notification reply.")
        fallback
    }

private fun VerifiedLiveActionLink.allowsNotificationReply(): Boolean =
    SharingPermission.ViewNotifications in delivery.consent.permissions &&
        SharingPermission.ReplyToNotifications in delivery.consent.permissions && validUntil > Clock.System.now()

private fun NotificationReply.encode(): ByteArray =
    JSONObject()
        .put("version", version)
        .put("source", target.sourceId)
        .put("app", target.app.id)
        .put("instance", target.instance)
        .put("revision", revision)
        .put("text", text)
        .toString()
        .encodeToByteArray()

private fun ByteArray.decodeReply(): NotificationReply? =
    try {
        val data = JSONObject(decodeToString(throwOnInvalidSequence = true))
        val app = NotificationApp(data.getString("app"))
        val id = NotificationId(data.getString("source"), app, data.getString("instance"))
        NotificationReply(id, data.getLong("revision"), data.getString("text"), data.getInt("version"))
    } catch (_: JSONException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    }
