package io.github.yildizib.mirrorline.server.account.presentation

import io.github.yildizib.mirrorline.account.application.SessionCredentials
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.SignInTransactions
import jakarta.servlet.http.HttpServletRequest
import org.springframework.http.CacheControl
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.DeleteMapping
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController

private const val TOKEN_LENGTH = 43
private const val BEARER_PREFIX = "Bearer "
private val tokenPattern = Regex("[A-Za-z0-9_-]{$TOKEN_LENGTH}")

internal fun bearerToken(authorization: String?): String? =
    authorization
        ?.takeIf { it.startsWith(BEARER_PREFIX, ignoreCase = true) }
        ?.substring(BEARER_PREFIX.length)
        ?.takeIf { it.length == TOKEN_LENGTH && tokenPattern.matches(it) }

@RestController
@RequestMapping("/api/v1/accounts/session")
internal class SessionController(
    private val sessions: SignInTransactions,
    private val limits: RegistrationRequestLimits,
    private val tokens: OpaqueSessionTokens,
) {
    @GetMapping
    fun check(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withToken(authorization, RegistrationOperation.CheckSession, servlet) {
            if (sessions.accepts(it)) ResponseEntity.noContent().build<Void>() else sessionRejected()
        }

    @PostMapping("/refresh")
    fun refresh(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withToken(authorization, RegistrationOperation.RefreshSession, servlet) {
            sessions.refresh(it)?.let(::sessionResponse) ?: sessionRejected()
        }

    @DeleteMapping
    fun revoke(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        withToken(authorization, RegistrationOperation.RevokeSession, servlet) {
            if (sessions.revoke(it)) ResponseEntity.noContent().build<Void>() else sessionRejected()
        }

    private fun withToken(
        authorization: String?,
        operation: RegistrationOperation,
        servlet: HttpServletRequest,
        action: (String) -> ResponseEntity<*>,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return sessionRejected()
        val retry = limits.retryAfterSeconds(operation, servlet.remoteAddr, tokens.hash(token))
        return if (retry == null) action(token) else accountRetryAfter(retry)
    }
}

internal fun sessionResponse(credentials: SessionCredentials): ResponseEntity<SessionResponse> {
    val body =
        SessionResponse(
            credentials.accessToken,
            credentials.refreshToken,
            credentials.accessExpiresAt.toString(),
            credentials.refreshExpiresAt.toString(),
        )
    return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(body)
}

private fun sessionRejected(): ResponseEntity<*> =
    ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(accountProblem(HttpStatus.UNAUTHORIZED, "SESSION_REJECTED"))

internal class SessionResponse(
    val accessToken: String,
    val refreshToken: String,
    val accessExpiresAt: String,
    val refreshExpiresAt: String,
)
