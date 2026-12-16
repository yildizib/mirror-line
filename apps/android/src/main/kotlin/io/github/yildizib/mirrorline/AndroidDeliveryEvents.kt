package io.github.yildizib.mirrorline

import android.database.sqlite.SQLiteException
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryEntry
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryEventGateway
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.NotificationPreferences
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsRecordPage
import io.github.yildizib.mirrorline.client.pairing.application.StatusCaptureScope
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.StatusDeliveryEvent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.security.GeneralSecurityException
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

// Receipt commit belongs to the protected delivery gateway, before acknowledgement.
@Suppress("TooManyFunctions")
internal class AndroidDeliveryEvents(
    private val crypto: AndroidDeliveryCrypto,
    private val signing: PairingDeviceKeys,
    private val recipientKeys: AndroidRecipientKeys,
    private val store: AndroidDeliveryStore,
    private val smsInbox: AndroidSmsInbox,
    private val queue: LocalDeliveryQueue,
    private val smsUpload: AndroidSmsUpload,
    private val clock: Clock = Clock.System,
    private val smsNotifications: AndroidSmsNotifications? = null,
    private val calls: AndroidCallDelivery? = null,
    private val notificationHistory: AndroidNotificationHistory? = null,
    private val notificationUpload: AndroidNotificationUpload? = null,
    private val notificationAlerts: AndroidMirroredNotificationAlerts? = null,
    private val deviceStatus: AndroidDeviceStatusStore? = null,
    private val deviceStatusAlerts: AndroidDeviceStatusAlerts? = null,
) : DeliveryEventGateway {
    private val sync = Mutex()

    override suspend fun sendStatus(link: VerifiedDeliveryLink): PairingResult<Unit> =
        onDeliveryStorage {
            val now = clock.now()
            val capture = StatusCaptureScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
            val sample = deviceStatus?.pending(capture.storageKey)?.takeUnless { it.isStaleAt(now) }
            val base = "${link.storageScope}:${link.consent.revision}:${link.lifecycleRevision}:${link.peer.publicKey}"
            val scope = sample?.let { "$base:${it.observedAt}" } ?: base
            store.discardOtherStatusEnvelopes(base, scope)
            val pending = store.pending(scope)
            val envelope =
                if (pending != null && JSONObject(pending).deliveryEnvelope().isValidAt(now)) {
                    pending
                } else {
                    if (pending != null) store.removePending(scope, pending)
                    val payload = sample?.let(StatusDeliveryEvent::encode) ?: StatusDeliveryEvent.encode()
                    val sealed = sealStatus(link, signing, crypto, now, payload).toDeliveryJson()
                    store.queue(scope, sealed.toString())
                }
            val result = queue.enqueue(link, JSONObject(envelope))
            if (result is PairingResult.Success) {
                if (sample != null) deviceStatus?.markSent(capture.storageKey, sample)
                store.removePending(scope, envelope)
            }
            result
        }

    override suspend fun sendSms(link: VerifiedDeliveryLink): PairingResult<Int> =
        onDeliveryStorage {
            smsUpload.sync(link)
        }

    override suspend fun sendCalls(link: VerifiedDeliveryLink): PairingResult<Int> =
        onDeliveryStorage { calls?.send(link) ?: PairingResult.Rejected }

    override suspend fun sendNotifications(link: VerifiedDeliveryLink): PairingResult<Int> =
        onDeliveryStorage { notificationUpload?.send(link) ?: PairingResult.Rejected }

    override suspend fun notificationHistory(scopes: List<NotificationHistoryScope>): NotificationHistoryPage? =
        onDeliveryStorage { notificationHistory?.history(scopes) }

    override suspend fun setNotificationPreferences(preferences: NotificationPreferences) =
        onDeliveryStorage {
            notificationHistory?.setPreferences(preferences)
            notificationAlerts?.clearAll()
            Unit
        }

    override suspend fun dismissNotification(
        scope: NotificationHistoryScope,
        id: NotificationId,
        revision: Long,
    ): Boolean =
        onDeliveryStorage {
            if (scope.sourceId != id.sourceId || notificationHistory?.dismiss(scope.storageKey, id, revision) != true) {
                return@onDeliveryStorage false
            }
            notificationAlerts?.clear(scope.storageKey, id)
            true
        }

    override suspend fun callHistory(scopes: List<CallHistoryScope>): List<CallHistoryEntry> =
        onDeliveryStorage { calls?.history(scopes).orEmpty() }

    override val callUpdates: Flow<Unit> get() = calls?.updates ?: emptyFlow()

    override suspend fun setSmsHistoryRetention(retention: SmsHistoryRetention) =
        onDeliveryStorage {
            smsInbox.setRetention(retention)
        }

    override suspend fun setSmsPrivacy(privacy: SmsPrivacy) = onDeliveryStorage { smsInbox.setPrivacy(privacy) }

    override suspend fun smsConversations(
        scopes: List<SmsHistoryScope>,
        query: String,
    ): SmsHistoryPage =
        onDeliveryStorage {
            smsInbox.page(scopes, query)
        }

    override suspend fun smsRecords(scopes: List<SmsHistoryScope>): SmsRecordPage =
        onDeliveryStorage {
            smsInbox.records(scopes)
        }

    override suspend fun markSmsRead(
        scopes: List<SmsHistoryScope>,
        conversation: SmsConversation,
    ): SmsHistoryPage =
        onDeliveryStorage {
            smsInbox.markRead(scopes, conversation)
            smsInbox.page(scopes)
        }

    override suspend fun receiveEvents(link: VerifiedDeliveryLink): PairingResult<Int> =
        onDeliveryStorage {
            when (val result = queue.fetch(link)) {
                is PairingResult.Success -> receivePage(link, result.value)
                PairingResult.Unavailable -> PairingResult.Unavailable
                PairingResult.Rejected -> PairingResult.Rejected
            }
        }

    private suspend fun receivePage(
        link: VerifiedDeliveryLink,
        envelopes: List<DeliveryEnvelope>,
    ): PairingResult<Int> {
        var result: PairingResult<Unit> = PairingResult.Success(Unit)
        for (envelope in envelopes) {
            result = commitAndAcknowledge(link, envelope)
            if (result !is PairingResult.Success) break
        }
        return when (result) {
            is PairingResult.Success -> PairingResult.Success(envelopes.size)
            PairingResult.Rejected -> PairingResult.Rejected
            PairingResult.Unavailable -> PairingResult.Unavailable
        }
    }

    private suspend fun commitAndAcknowledge(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
    ): PairingResult<Unit> {
        val header = envelope.header
        val message = header.messageId
        val matchesRoute =
            header.senderId == link.peer.device.deviceId &&
                header.recipientId == link.local.deviceId &&
                header.authorityGeneration == link.local.generation &&
                header.permission in link.consent.permissions
        val payload =
            if (matchesRoute) {
                crypto.open(envelope, link.peerSigningKey, recipientKeys.key(link.local), clock.now())
            } else {
                null
            }
        val committed = payload != null && commitEvent(link, envelope, payload)
        return if (committed) queue.acknowledge(link, message) else PairingResult.Rejected
    }

    private fun commitEvent(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
        payload: ByteArray,
    ): Boolean {
        val message = envelope.header.messageId
        return when {
            envelope.header.permission == SharingPermission.ViewCalls -> {
                calls?.commit(link, envelope, payload) == true
            }

            envelope.header.permission == SharingPermission.ViewNotifications -> {
                commitNotification(link, envelope, payload)
            }

            envelope.header.permission == SharingPermission.ViewStatus -> {
                commitStatus(link, envelope, payload)
            }

            else -> {
                commitSms(link, envelope, payload)
            }
        }
    }

    private fun commitStatus(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
        payload: ByteArray,
    ): Boolean {
        val scope = link.storageScope
        val header = envelope.header
        if (StatusDeliveryEvent.matches(header, payload)) {
            return store.commitStatus(scope, header.messageId, envelope.toDeliveryJson().toString(), payload)
        }
        val now = clock.now()
        val deadline = now + 1.minutes
        val observation = StatusDeliveryEvent.observation(header, payload)?.takeIf { it.observedAt <= deadline }
        val fingerprint = signing.digest(envelope.signedBytes()).toHexString()
        val result =
            observation?.let { sample ->
                deviceStatus?.commit(link.deviceStatusScope, header.messageId, fingerprint, sample)
            }
        if (result == StatusCommit.LowBattery && observation != null && !observation.isStaleAt(now)) {
            deviceStatusAlerts?.lowBattery(header.senderId)
        }
        return result != null && result != StatusCommit.Conflict
    }

    private fun commitNotification(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
        payload: ByteArray,
    ): Boolean {
        val event = NotificationEventJson.decode(payload)?.takeIf { it.matches(envelope.header) }
        val history = notificationHistory
        if (event == null || history == null) return false
        val fingerprint = signing.digest(envelope.signedBytes()).toHexString()
        val result = history.applyEvent(link.storageScope, envelope.header.messageId, fingerprint, event)
        if (result == NotificationCommit.Applied) notificationAlerts?.apply(link.storageScope, event)
        return result != NotificationCommit.Conflict
    }

    private fun commitSms(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
        payload: ByteArray,
    ): Boolean {
        val sms = SmsEventJson.decode(envelope.header, payload) ?: return false
        val message = envelope.header.messageId
        val fingerprint = signing.digest(envelope.signedBytes()).toHexString()
        val committed = smsInbox.commitReceipt(link.storageScope, message, fingerprint, sms)
        if (committed == SmsReceiptCommit.New) {
            smsNotifications?.incoming(link, message, sms, smsInbox.privacy())
        }
        return committed != SmsReceiptCommit.Conflict
    }

    private suspend fun <T> onDeliveryStorage(operation: suspend () -> T): T =
        withContext(Dispatchers.IO) {
            sync.withLock {
                try {
                    operation()
                } catch (cause: SQLiteException) {
                    throw PairingStorageException(cause)
                } catch (cause: JSONException) {
                    throw PairingStorageException(cause)
                } catch (cause: GeneralSecurityException) {
                    throw PairingStorageException(cause)
                }
            }
        }
}

private suspend fun sealStatus(
    link: VerifiedDeliveryLink,
    signing: PairingDeviceKeys,
    crypto: AndroidDeliveryCrypto,
    now: Instant,
    payload: ByteArray,
): DeliveryEnvelope {
    val publicKey = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(link.peer.publicKey)
    val header =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            UUID.randomUUID().toString(),
            link.local.deviceId,
            link.peer.device.deviceId,
            link.local.generation,
            signing.digest(publicKey).toHexString(),
            now + 15.minutes,
            DeliveryPurpose.Event,
            StatusDeliveryEvent.permission,
        )
    return crypto.seal(header, publicKey, payload, now)
}

internal val VerifiedDeliveryLink.storageScope: String
    get() = SmsHistoryScope(local, challengeId, peer.device.deviceId).storageKey

internal val VerifiedDeliveryLink.deviceStatusScope: String
    get() = "$storageScope:${consent.revision}:$lifecycleRevision"
