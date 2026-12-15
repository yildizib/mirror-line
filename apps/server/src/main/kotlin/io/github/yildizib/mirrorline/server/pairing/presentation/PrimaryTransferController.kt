package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransferContext
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.server.account.presentation.accountProblem
import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import org.springframework.http.CacheControl
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController
import java.util.UUID
import kotlin.time.Instant

@RestController
@RequestMapping("/api/v1/primary-transfer")
internal class PrimaryTransferController(
    private val transfers: PrimaryTransferTransactions,
) {
    @PostMapping("/context")
    fun context(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestBody request: PairingOfferRequest,
    ): ResponseEntity<*> {
        val context = bearerToken(authorization)?.let { transfers.context(it, request.publicKey) } ?: return rejected()
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(context)
    }

    @PostMapping("/approve")
    fun approve(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        @RequestBody request: TransferApprovalRequest,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return rejected()
        val proof = request.proof()
        return if (proof != null && transfers.approve(token, proof, request.possession)) {
            ResponseEntity.noContent().build<Void>()
        } else {
            rejected()
        }
    }

    private fun rejected(): ResponseEntity<*> {
        val problem = accountProblem(HttpStatus.BAD_REQUEST, "PRIMARY_TRANSFER_REJECTED")
        return ResponseEntity.badRequest().body(problem)
    }
}

internal class TransferApprovalRequest(
    val requestId: UUID,
    val installationId: UUID,
    val publicKey: String,
    val expiresAt: String,
    val context: PrimaryTransferContext,
    val possession: String,
    val approval: String,
) {
    fun proof(): SignedPrimaryTransfer? =
        try {
            val deadline = Instant.parse(expiresAt)
            val incoming = IncomingPrimary(requestId.toString(), installationId.toString(), publicKey, deadline)
            SignedPrimaryTransfer(PrimaryTransfer(incoming, context), approval)
        } catch (_: IllegalArgumentException) {
            null
        }
}
