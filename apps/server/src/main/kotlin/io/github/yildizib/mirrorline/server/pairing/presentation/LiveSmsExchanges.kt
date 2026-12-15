package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import io.github.yildizib.mirrorline.server.pairing.infrastructure.LiveSmsStamp
import org.springframework.http.CacheControl
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.stereotype.Component
import org.springframework.web.context.request.async.DeferredResult
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

private const val LIVE_WAIT_MILLIS = 4_000L
private const val LIVE_SMS_STATUS_HEADER = "MirrorLine-Live-SMS"

/** Holds HTTP response handles only. A disconnected Source never acquires a backlog. */
@Component
internal class LiveSmsExchanges {
    private val receivers = ConcurrentHashMap<UUID, SourceReceiver>()
    private val replies = ConcurrentHashMap<UUID, PrimaryReply>()

    fun receive(
        challenge: UUID,
        stamp: LiveSmsStamp,
    ): DeferredResult<ResponseEntity<*>> {
        val response = DeferredResult<ResponseEntity<*>>(LIVE_WAIT_MILLIS, liveStatus(HttpStatus.NO_CONTENT))
        val receiver = SourceReceiver(stamp, response)
        response.onCompletion { receivers.remove(challenge, receiver) }
        if (receivers.putIfAbsent(challenge, receiver) != null) {
            response.setResult(liveStatus(HttpStatus.CONFLICT))
        }
        return response
    }

    fun send(
        challenge: UUID,
        stamp: LiveSmsStamp,
        wire: DeliveryEnvelopeWire,
    ): DeferredResult<ResponseEntity<*>> {
        val response = DeferredResult<ResponseEntity<*>>(LIVE_WAIT_MILLIS, liveStatus(HttpStatus.GATEWAY_TIMEOUT))
        val receiver = receivers[challenge]?.takeIf { it.stamp == stamp }
        val reply = PrimaryReply(UUID.randomUUID(), stamp, wire.permission, response)
        if (receiver == null || !handoff(challenge, receiver, reply, wire)) {
            val offline =
                ResponseEntity
                    .status(HttpStatus.SERVICE_UNAVAILABLE)
                    .cacheControl(CacheControl.noStore())
                    .header(LIVE_SMS_STATUS_HEADER, "no-receiver")
                    .build<Void>()
            response.setResult(offline)
        }
        return response
    }

    fun complete(
        challenge: UUID,
        exchange: UUID,
        stamp: LiveSmsStamp,
        result: DeliveryEnvelopeWire,
    ): Boolean {
        val reply = replies[challenge] ?: return false
        return reply.id == exchange && reply.stamp == stamp && reply.permission == result.permission &&
            reply.response.setResult(ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(result))
    }

    private fun handoff(
        challenge: UUID,
        receiver: SourceReceiver,
        reply: PrimaryReply,
        envelope: DeliveryEnvelopeWire,
    ): Boolean {
        if (replies.putIfAbsent(challenge, reply) != null) return false
        reply.response.onCompletion { replies.remove(challenge, reply) }
        val liveRequest = LiveSmsRequest(reply.id, envelope)
        val delivered =
            receivers.remove(challenge, receiver) &&
                receiver.response.setResult(ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(liveRequest))
        if (!delivered) replies.remove(challenge, reply)
        return delivered
    }
}

private data class SourceReceiver(
    val stamp: LiveSmsStamp,
    val response: DeferredResult<ResponseEntity<*>>,
)

private data class PrimaryReply(
    val id: UUID,
    val stamp: LiveSmsStamp,
    val permission: String,
    val response: DeferredResult<ResponseEntity<*>>,
)

private data class LiveSmsRequest(
    val exchange: UUID,
    val envelope: DeliveryEnvelopeWire,
)

internal fun liveStatus(status: HttpStatus): ResponseEntity<Void> =
    ResponseEntity.status(status).cacheControl(CacheControl.noStore()).build()
