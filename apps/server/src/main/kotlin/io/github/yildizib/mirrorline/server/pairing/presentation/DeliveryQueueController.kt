package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.server.account.presentation.accountProblem
import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.application.QueuedDeliveryEnvelope
import io.github.yildizib.mirrorline.server.pairing.infrastructure.DeliveryQueueTransactions
import org.springframework.http.CacheControl
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController
import java.util.UUID

private const val MAX_DELIVERY_PAGE = 16

@RestController
@RequestMapping("/api/v1/delivery/queue/{challenge}")
internal class DeliveryQueueController(
    private val queue: DeliveryQueueTransactions,
) {
    @PostMapping
    fun enqueue(
        @PathVariable challenge: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestBody envelope: QueuedDeliveryEnvelope,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return deliveryDenied()
        return if (queue.enqueue(token, challenge, envelope)) {
            ResponseEntity.accepted().cacheControl(CacheControl.noStore()).build<Void>()
        } else {
            deliveryDenied()
        }
    }

    @GetMapping
    fun fetch(
        @PathVariable challenge: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestParam(defaultValue = "0") after: Long,
        @RequestParam(defaultValue = "16") limit: Int,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return deliveryDenied()
        val page = queue.fetch(token, challenge, after.coerceAtLeast(0), limit.coerceIn(1, MAX_DELIVERY_PAGE))
        return page?.let { ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(it) } ?: deliveryDenied()
    }

    @PostMapping("/{message}/ack")
    fun acknowledge(
        @PathVariable challenge: UUID,
        @PathVariable message: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return deliveryDenied()
        return if (queue.acknowledge(token, challenge, message)) {
            ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build<Void>()
        } else {
            deliveryDenied()
        }
    }
}

private fun deliveryDenied(): ResponseEntity<*> {
    val problem = accountProblem(HttpStatus.FORBIDDEN, "DELIVERY_REJECTED")
    return ResponseEntity.status(HttpStatus.FORBIDDEN).body(problem)
}
