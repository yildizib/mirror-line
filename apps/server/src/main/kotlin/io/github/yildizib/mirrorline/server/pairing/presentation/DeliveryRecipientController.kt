package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.server.account.presentation.accountProblem
import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.infrastructure.DeliveryRecipientDirectory
import org.springframework.http.CacheControl
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController
import java.util.UUID

@RestController
@RequestMapping("/api/v1/delivery/recipient-key")
internal class DeliveryRecipientController(
    private val directory: DeliveryRecipientDirectory,
) {
    @GetMapping
    fun device(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestParam(required = false) sourceChallenge: UUID?,
    ): ResponseEntity<*> {
        val device = bearerToken(authorization)?.let { directory.device(it, sourceChallenge) } ?: return denied()
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(device)
    }

    @PostMapping
    fun register(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestParam(required = false) sourceChallenge: UUID?,
        @RequestBody request: RecipientKeyRequest,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return denied()
        return if (directory.register(token, sourceChallenge, request.binding, request.signature)) {
            ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build<Void>()
        } else {
            denied()
        }
    }

    @GetMapping("/peer")
    fun peer(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestParam sourceChallenge: UUID,
        @RequestParam(defaultValue = "false") asSource: Boolean,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return denied()
        val peer = directory.peer(token, sourceChallenge, asSource)
        return peer?.let { ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(it) } ?: denied()
    }
}

internal data class RecipientKeyRequest(
    val binding: RecipientKeyBinding,
    val signature: String,
)

private fun denied(): ResponseEntity<*> {
    val problem = accountProblem(HttpStatus.FORBIDDEN, "RECIPIENT_KEY_REJECTED")
    return ResponseEntity.status(HttpStatus.FORBIDDEN).body(problem)
}
