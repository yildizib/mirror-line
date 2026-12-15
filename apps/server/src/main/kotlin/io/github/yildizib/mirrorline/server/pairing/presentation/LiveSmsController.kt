package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import io.github.yildizib.mirrorline.server.pairing.infrastructure.DeliveryRecipientDirectory
import io.github.yildizib.mirrorline.server.pairing.infrastructure.LiveDeliveryChannel
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.context.request.async.DeferredResult
import java.time.Clock
import java.util.UUID

@RestController
@RequestMapping("/api/v1/delivery/{channel:sms-live|notification-live}/{challenge}")
internal class LiveSmsController(
    private val directory: DeliveryRecipientDirectory,
    private val exchanges: LiveSmsExchanges,
    private val clock: Clock,
) {
    private val notificationExchanges = LiveSmsExchanges()

    @GetMapping("/receive")
    fun receive(
        @PathVariable challenge: UUID,
        @PathVariable channel: String,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
    ): DeferredResult<ResponseEntity<*>> {
        val route = liveChannel(channel)
        val authority = bearerToken(authorization)?.let { directory.liveActionAuthority(it, challenge, true, route) }
        return if (authority?.canReceive == true) exchangeFor(route).receive(challenge, authority.stamp) else denied()
    }

    @PostMapping
    fun send(
        @PathVariable challenge: UUID,
        @PathVariable channel: String,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestBody envelope: DeliveryEnvelopeWire,
    ): DeferredResult<ResponseEntity<*>> {
        val route = liveChannel(channel)
        val authority = bearerToken(authorization)?.let { directory.liveActionAuthority(it, challenge, false, route) }
        return if (authority?.accepts(envelope, asSource = false, clock.instant()) == true) {
            exchangeFor(route).send(challenge, authority.stamp, envelope)
        } else {
            denied()
        }
    }

    @PostMapping("/result/{exchange}")
    fun report(
        @PathVariable challenge: UUID,
        @PathVariable channel: String,
        @PathVariable exchange: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestBody envelope: DeliveryEnvelopeWire,
    ): ResponseEntity<Void> {
        val route = liveChannel(channel)
        val authority = bearerToken(authorization)?.let { directory.liveActionAuthority(it, challenge, true, route) }
        if (authority?.accepts(envelope, asSource = true, clock.instant()) != true) {
            return liveStatus(HttpStatus.FORBIDDEN)
        }
        val completed = exchangeFor(route).complete(challenge, exchange, authority.stamp, envelope)
        return liveStatus(if (completed) HttpStatus.NO_CONTENT else HttpStatus.NOT_FOUND)
    }

    private fun exchangeFor(channel: LiveDeliveryChannel): LiveSmsExchanges =
        when (channel) {
            LiveDeliveryChannel.Sms -> exchanges
            LiveDeliveryChannel.Notifications -> notificationExchanges
        }
}

private fun liveChannel(path: String): LiveDeliveryChannel =
    when (path) {
        "sms-live" -> LiveDeliveryChannel.Sms
        "notification-live" -> LiveDeliveryChannel.Notifications
        else -> error("Unmapped live delivery channel.")
    }

private fun denied(): DeferredResult<ResponseEntity<*>> =
    DeferredResult<ResponseEntity<*>>().apply { setResult(liveStatus(HttpStatus.FORBIDDEN)) }
