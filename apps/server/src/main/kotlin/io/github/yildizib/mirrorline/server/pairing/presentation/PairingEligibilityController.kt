package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.presentation.RegistrationOperation
import io.github.yildizib.mirrorline.server.account.presentation.RegistrationRequestLimits
import io.github.yildizib.mirrorline.server.account.presentation.accountProblem
import io.github.yildizib.mirrorline.server.account.presentation.accountRetryAfter
import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingEligibilityReads
import io.github.yildizib.mirrorline.server.pairing.infrastructure.SourceEligibility
import jakarta.servlet.http.HttpServletRequest
import org.springframework.http.CacheControl
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController

@RestController
@RequestMapping("/api/v1/pairing")
internal class PairingEligibilityController(
    private val reads: PairingEligibilityReads,
    private val limits: RegistrationRequestLimits,
    private val tokens: OpaqueSessionTokens,
) {
    @GetMapping("/eligibility")
    fun eligibility(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return rejected()
        val key = tokens.hash(token)
        val retry = limits.retryAfterSeconds(RegistrationOperation.ReadPairingEligibility, servlet.remoteAddr, key)
        return if (retry != null) {
            accountRetryAfter(retry)
        } else {
            reads.forMain(token)?.let { ok(it.body()) } ?: rejected()
        }
    }

    private fun rejected(): ResponseEntity<*> {
        val problem = accountProblem(HttpStatus.BAD_REQUEST, "PAIRING_REJECTED")
        return ResponseEntity.badRequest().body(problem)
    }

    private fun <T : Any> ok(value: T): ResponseEntity<T> {
        val cache = CacheControl.noStore()
        return ResponseEntity.ok().cacheControl(cache).body(value)
    }
}

internal class PairingEligibilityResponse(
    val sourceLimit: Int,
    val sourceCount: Long,
    val eligible: Boolean,
)

private fun SourceEligibility.body(): PairingEligibilityResponse {
    val response = PairingEligibilityResponse(sourceLimit, sourceCount, eligible)
    return response
}
