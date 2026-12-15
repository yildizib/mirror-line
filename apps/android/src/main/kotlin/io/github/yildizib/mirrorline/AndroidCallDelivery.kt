package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryEntry
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Instant

internal class AndroidCallDelivery(
    private val context: Context,
    private val store: AndroidCallStore,
    private val crypto: AndroidDeliveryCrypto,
    private val keys: AndroidPairingKeys,
    private val queue: LocalDeliveryQueue,
    private val notifications: AndroidCallNotifications? = null,
    private val activeSim: (Int) -> CallSim? = context::activeCallSim,
) {
    private val changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
    val updates = changes.asSharedFlow()

    suspend fun send(link: VerifiedDeliveryLink): PairingResult<Int> =
        if (SharingPermission.ViewCalls in link.consent.permissions) sendPending(link) else PairingResult.Rejected

    private suspend fun sendPending(link: VerifiedDeliveryLink): PairingResult<Int> {
        val scope = CallCaptureScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
        var count = 0
        for (item in store.pending(scope, Clock.System.now().toEpochMilliseconds())) {
            if (!eligible(scope, item)) continue
            when (val result = send(link, scope, item)) {
                is PairingResult.Success -> count += result.value
                PairingResult.Unavailable, PairingResult.Rejected -> return result
            }
        }
        return PairingResult.Success(count)
    }

    private suspend fun send(
        link: VerifiedDeliveryLink,
        scope: CallCaptureScope,
        item: PendingCall,
    ): PairingResult<Int> {
        val envelope = item.envelope ?: seal(link, item).takeIf { store.saveEnvelope(item.id, it) }
        if (envelope == null || !eligible(scope, item)) return PairingResult.Success(0)
        return when (queue.enqueue(link, org.json.JSONObject(envelope))) {
            is PairingResult.Success -> {
                store.uploaded(item.id)
                PairingResult.Success(1)
            }

            PairingResult.Unavailable -> {
                PairingResult.Unavailable
            }

            PairingResult.Rejected -> {
                PairingResult.Rejected
            }
        }
    }

    private fun eligible(
        scope: CallCaptureScope,
        item: PendingCall,
    ): Boolean {
        val sim = item.event.call.sim
        return item.expires > Clock.System.now().toEpochMilliseconds() &&
            activeSim(sim.slot) == sim && store.granted(scope, sim)
    }

    private suspend fun seal(
        link: VerifiedDeliveryLink,
        item: PendingCall,
    ): String {
        val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(link.peer.publicKey)
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                item.id,
                link.local.deviceId,
                link.peer.device.deviceId,
                link.local.generation,
                keys.digest(key).toHexString(),
                Instant.fromEpochMilliseconds(item.expires),
                DeliveryPurpose.Event,
                SharingPermission.ViewCalls,
            )
        val payload = CallEventJson.encode(item.event)
        return crypto.seal(header, key, payload, Clock.System.now()).toDeliveryJson().toString()
    }

    fun commit(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
        payload: ByteArray,
    ): Boolean {
        val event = CallEventJson.decode(payload)?.takeIf { it.matches(envelope.header) } ?: return false
        val fingerprint = keys.digest(envelope.signedBytes()).toHexString()
        val result = store.commit(link.storageScope, envelope.header.messageId, fingerprint, event)
        if (result == CallReceipt.Advanced) {
            changes.tryEmit(Unit)
            notifications?.observe(link.storageScope, event)
        }
        return result != CallReceipt.Conflict
    }

    fun history(scopes: List<CallHistoryScope>): List<CallHistoryEntry> =
        scopes.flatMap { scope ->
            val key = SmsHistoryScope(scope.local, scope.challengeId, scope.sourceId).storageKey
            store.history(key).map { event -> CallHistoryEntry(scope, event) }
        }
}

internal fun Context.callSim(line: AndroidSmsLine): CallSim =
    AndroidSmsOutbox(this).use {
        val sim = it.activate(line)
        CallSim(sim.slot, sim.activationId)
    }

private fun Context.activeCallSim(slot: Int): CallSim? =
    AndroidSmsSubscriptions(this).active().singleOrNull { it.slot == slot }?.let(::callSim)
