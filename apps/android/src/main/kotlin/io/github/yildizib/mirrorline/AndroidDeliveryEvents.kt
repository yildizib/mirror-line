package io.github.yildizib.mirrorline

import android.database.sqlite.SQLiteException
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryEventGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.StatusDeliveryEvent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

internal class AndroidDeliveryEvents(
    private val crypto: AndroidDeliveryCrypto,
    private val signing: PairingDeviceKeys,
    private val recipientKeys: AndroidRecipientKeys,
    private val store: AndroidDeliveryStore,
    private val queue: LocalDeliveryQueue,
    private val clock: Clock = Clock.System,
) : DeliveryEventGateway {
    private val sync = Mutex()

    override suspend fun sendStatus(link: VerifiedDeliveryLink): PairingResult<Unit> =
        onDeliveryStorage {
            val scope = "${link.storageScope}:${link.consentRevision}:${link.lifecycleRevision}:${link.peer.publicKey}"
            val envelope = pendingStatus(scope) ?: store.queue(scope, sealStatus(link).toDeliveryJson().toString())
            val result = queue.enqueue(link, JSONObject(envelope))
            if (result is PairingResult.Success) store.removePending(scope, envelope)
            result
        }

    override suspend fun receiveStatus(link: VerifiedDeliveryLink): PairingResult<Int> =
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
                header.authorityGeneration == link.local.generation
        val payload =
            if (matchesRoute) {
                crypto.open(envelope, link.peerSigningKey, recipientKeys.key(link.local), clock.now())
            } else {
                null
            }
        val committed =
            payload != null && StatusDeliveryEvent.matches(header, payload) &&
                store.commitStatus(link.storageScope, message, envelope.toDeliveryJson().toString(), payload)
        return if (committed) queue.acknowledge(link, message) else PairingResult.Rejected
    }

    private fun pendingStatus(scope: String): String? {
        val pending = store.pending(scope) ?: return null
        return if (JSONObject(pending).deliveryEnvelope().isValidAt(clock.now())) {
            pending
        } else {
            store.removePending(scope, pending)
            null
        }
    }

    private suspend fun sealStatus(link: VerifiedDeliveryLink): DeliveryEnvelope {
        val publicKey = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(link.peer.publicKey)
        val now = clock.now()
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
        return crypto.seal(header, publicKey, StatusDeliveryEvent.encode(), now)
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
                }
            }
        }
}

private val VerifiedDeliveryLink.storageScope: String
    get() = "${local.accountId}:${local.deviceId}:${local.generation}:$challengeId:${peer.device.deviceId}"
