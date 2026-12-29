package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import io.github.yildizib.mirrorline.server.account.presentation.RegistrationOperation
import io.github.yildizib.mirrorline.server.account.presentation.RegistrationRequestLimits
import io.github.yildizib.mirrorline.server.account.presentation.accountProblem
import io.github.yildizib.mirrorline.server.account.presentation.accountRetryAfter
import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingReveals
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.SourceCancellation
import io.github.yildizib.mirrorline.server.pairing.infrastructure.SourceConsentTransactions
import jakarta.servlet.http.HttpServletRequest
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
import org.springframework.web.bind.annotation.RestController
import java.util.UUID
import kotlin.time.Instant

@RestController
@RequestMapping("/api/v1/pairing")
@Suppress("TooManyFunctions") // One controller owns every pairing endpoint of the protocol.
internal class PairingController(
    private val pairing: PairingTransactions,
    private val progress: PairingProgress,
    private val limits: RegistrationRequestLimits,
    private val sourceConsent: SourceConsentTransactions,
    private val reveals: PairingReveals,
) {
    @PostMapping
    fun offer(
        @RequestBody request: PairingOfferRequest,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> {
        val retry = limits.retryAfterSeconds(RegistrationOperation.OfferPairing, servlet.remoteAddr, servlet.remoteAddr)
        return if (retry == null) {
            request.sourceDevice()?.let { pairing.offer(request.publicKey, it) }?.let {
                ok(SourceOfferResponse(it.offer.publicView(), it.credential, it.manualCode))
            } ?: rejected()
        } else {
            accountRetryAfter(retry)
        }
    }

    @PostMapping("/{id}/claim")
    fun claim(
        @PathVariable id: UUID,
        @RequestBody request: PairingClaimRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            val expiry = parseInstant(request.expiresAt)
            val scanned = expiry?.let { PairingOffer(id.toString(), request.sourceKeyId, it) }
            val commitment = request.commitment
            scanned
                ?.takeIf { commitment != null }
                ?.let { pairing.claim(token, it, request.primaryPublicKey, checkNotNull(commitment)) }
                ?.let { ok(it.publicView()) } ?: rejected()
        }

    @GetMapping("/{id}/source")
    fun sourceStatus(
        @PathVariable id: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            progress.forSource(id, token)?.let { ok(it.publicView()) } ?: rejected()
        }

    @PostMapping("/manual-claim")
    fun manualClaim(
        @RequestBody request: ManualPairingClaimRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization)
        val commitment = request.commitment
        if (token == null || commitment == null) return rejected()
        val ip = servlet.remoteAddr
        val retry = limits.retryAfterSeconds(RegistrationOperation.ClaimManualPairing, ip, ip)
        return if (retry != null) {
            accountRetryAfter(retry)
        } else {
            val claimed = pairing.claimManual(token, request.code, request.primaryPublicKey, commitment)
            claimed?.let { ok(it.publicView()) } ?: rejected()
        }
    }

    @GetMapping("/{id}/primary")
    fun primaryStatus(
        @PathVariable id: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            progress.forPrimary(id, token)?.let { ok(it.publicView()) } ?: rejected()
        }

    @PostMapping("/{id}/source-confirmation")
    fun confirm(
        @PathVariable id: UUID,
        @RequestBody request: SourceProofRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            if (pairing.confirmSource(id, token, request.signature)) {
                ResponseEntity.noContent().build<Void>()
            } else {
                rejected()
            }
        }

    @PostMapping("/{id}/source-cancellation")
    fun cancel(
        @PathVariable id: UUID,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            when (pairing.cancelSource(id, token)) {
                SourceCancellation.Cancelled -> {
                    noContent()
                }

                SourceCancellation.AlreadyLinked -> {
                    ResponseEntity
                        .status(HttpStatus.CONFLICT)
                        .body(accountProblem(HttpStatus.CONFLICT, "PAIRING_ALREADY_LINKED"))
                }

                SourceCancellation.Rejected -> {
                    rejected()
                }
            }
        }

    @PostMapping("/{id}/source-reveal")
    fun revealSource(
        @PathVariable id: UUID,
        @RequestBody request: NonceRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            val nonce = request.nonce()
            if (nonce != null && reveals.revealSource(id, token, nonce)) noContent() else rejected()
        }

    @PostMapping("/{id}/primary-reveal")
    fun revealPrimary(
        @PathVariable id: UUID,
        @RequestBody request: NonceRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            val nonce = request.nonce()
            if (nonce != null && reveals.revealPrimary(token, id, nonce)) noContent() else rejected()
        }

    @PostMapping("/{id}/approve")
    fun approve(
        @PathVariable id: UUID,
        @RequestBody request: PrimaryApprovalRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { token ->
            val validity = parseInstant(request.validUntil)
            if (validity != null && pairing.approve(token, id, request.approval(validity))) {
                ResponseEntity.noContent().build<Void>()
            } else {
                rejected()
            }
        }

    @PostMapping("/{id}/source-consent")
    fun updateSourceConsent(
        @PathVariable id: UUID,
        @RequestBody request: SourceConsentRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withPairingToken(id, authorization, servlet) { credential ->
            val consent = request.consent()
            if (consent != null && sourceConsent.update(id, credential, consent, request.signature)) {
                ResponseEntity.noContent().build<Void>()
            } else {
                rejected()
            }
        }

    private fun withPairingToken(
        id: UUID,
        authorization: String?,
        servlet: HttpServletRequest,
        action: (String) -> ResponseEntity<*>,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return rejected()
        val retry = limits.retryAfterSeconds(RegistrationOperation.TouchPairing, servlet.remoteAddr, id.toString())
        return if (retry == null) action(token) else accountRetryAfter(retry)
    }

    private fun noContent(): ResponseEntity<*> = ResponseEntity.noContent().build<Void>()

    private fun rejected(): ResponseEntity<*> {
        val problem = accountProblem(HttpStatus.BAD_REQUEST, "PAIRING_REJECTED")
        return ResponseEntity.badRequest().body(problem)
    }

    private fun <T : Any> ok(value: T): ResponseEntity<T> =
        ResponseEntity
            .ok()
            .cacheControl(CacheControl.noStore())
            .body(value)
}

internal class PairingOfferRequest(
    val publicKey: String,
    val device: SourceDeviceRequest?,
) {
    fun sourceDevice(): SourceDevice? =
        device?.let { text ->
            runCatching { SourceDevice(checkNotNull(text.model), checkNotNull(text.androidVersion)) }.getOrNull()
        }
}

internal class SourceDeviceRequest(
    val model: String?,
    val androidVersion: String?,
)

internal class NonceRequest(
    val nonce: String?,
) {
    fun nonce(): PairingNonce? = nonce?.let { runCatching { PairingNonce(it) }.getOrNull() }
}

internal class PairingClaimRequest(
    val sourceKeyId: String,
    val expiresAt: String,
    val primaryPublicKey: String,
    val commitment: String?,
)

internal class ManualPairingClaimRequest(
    val code: String,
    val primaryPublicKey: String,
    val commitment: String?,
)

internal class SourceProofRequest(
    val signature: String,
)

internal class SourceConsentRequest(
    val revision: Long,
    val permissions: Set<String>,
    val signature: String,
) {
    fun consent(): SourceConsent? {
        val selected = SharingPermission.entries.filterTo(mutableSetOf()) { it.id in permissions }
        return SourceConsent(revision, selected).takeIf { revision > 0 && selected.size == permissions.size }
    }
}

internal class PrimaryApprovalRequest(
    val revision: Long,
    val validUntil: String,
    val confirmationSignature: String,
    val authorizationSignature: String,
) {
    fun approval(validity: Instant): PairingApproval =
        PairingApproval(
            revision,
            validity,
            confirmationSignature,
            authorizationSignature,
        )
}

private fun parseInstant(value: String): Instant? =
    try {
        Instant.parse(value)
    } catch (_: IllegalArgumentException) {
        null
    }
