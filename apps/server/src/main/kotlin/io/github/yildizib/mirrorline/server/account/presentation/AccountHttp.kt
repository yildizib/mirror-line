package io.github.yildizib.mirrorline.server.account.presentation

import org.springframework.http.HttpStatus
import org.springframework.http.ProblemDetail
import org.springframework.http.ResponseEntity
import java.util.UUID

private const val MAX_EMAIL_LENGTH = 254
internal const val MAX_PASSWORD_LENGTH = 128
private val emailPattern = Regex("[a-z0-9.!#\\$%&'*+/=?^_`{|}~-]+@[a-z0-9-]+(?:\\.[a-z0-9-]+)+")

internal fun accountEmail(address: String?): String? =
    address
        ?.trim()
        ?.lowercase()
        ?.takeIf { it.length <= MAX_EMAIL_LENGTH && emailPattern.matches(it) }

internal fun accountProblem(
    status: HttpStatus,
    code: String,
): ProblemDetail =
    ProblemDetail.forStatus(status).apply {
        setProperty("code", code)
        setProperty("traceId", UUID.randomUUID().toString())
    }

internal fun accountRetryAfter(retry: Long): ResponseEntity<ProblemDetail> =
    ResponseEntity
        .status(HttpStatus.TOO_MANY_REQUESTS)
        .header("Retry-After", retry.toString())
        .body(accountProblem(HttpStatus.TOO_MANY_REQUESTS, "TOO_MANY_REQUESTS"))
