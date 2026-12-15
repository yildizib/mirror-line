package io.github.yildizib.mirrorline.server.account.presentation

import io.github.yildizib.mirrorline.account.application.RegistrationResult
import io.github.yildizib.mirrorline.account.application.VerificationResult
import io.github.yildizib.mirrorline.server.account.infrastructure.RegistrationTransactions
import jakarta.servlet.http.HttpServletRequest
import org.springframework.http.HttpStatus
import org.springframework.http.ProblemDetail
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController
import java.util.UUID

private const val MAX_EMAIL_LENGTH = 254
private const val MAX_PASSWORD_LENGTH = 128
private const val MAX_CODE_LENGTH = 6

@RestController
@RequestMapping("/api/v1/accounts")
internal class RegistrationController(
    private val registration: RegistrationTransactions,
    private val limits: RegistrationRequestLimits,
) {
    @PostMapping
    fun register(
        @RequestBody request: CreateAccountRequest,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        requestByEmail(RegistrationOperation.Register, request.email, servlet) { email ->
            val password = request.password.orEmpty()
            if (password.length > MAX_PASSWORD_LENGTH) {
                invalid("ACCOUNT_DETAILS_INVALID")
            } else {
                when (registration.register(email, password)) {
                    RegistrationResult.Accepted -> ResponseEntity.accepted().build<Void>()
                    RegistrationResult.PasswordRejected -> invalid("ACCOUNT_DETAILS_INVALID")
                }
            }
        }

    @PostMapping("/email-verification")
    fun verify(
        @RequestBody request: VerifyEmailRequest,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        requestByEmail(RegistrationOperation.Verify, request.email, servlet) { email ->
            val code = request.code.orEmpty()
            if (code.length <= MAX_CODE_LENGTH && registration.verify(email, code) == VerificationResult.Verified) {
                ResponseEntity.noContent().build<Void>()
            } else {
                invalid("VERIFICATION_REJECTED")
            }
        }

    @PostMapping("/email-verification/resend")
    fun resend(
        @RequestBody request: ResendEmailRequest,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> =
        requestByEmail(RegistrationOperation.Resend, request.email, servlet) { email ->
            registration.resend(email)
            ResponseEntity.accepted().build<Void>()
        }

    private fun requestByEmail(
        operation: RegistrationOperation,
        address: String?,
        servlet: HttpServletRequest,
        action: (String) -> ResponseEntity<*>,
    ): ResponseEntity<*> {
        val email = address?.trim()?.lowercase().orEmpty()
        if (email.length > MAX_EMAIL_LENGTH || !emailPattern.matches(email)) return invalid("ACCOUNT_DETAILS_INVALID")
        val retry = limits.retryAfterSeconds(operation, servlet.remoteAddr, email)
        return if (retry == null) action(email) else tooManyRequests(retry)
    }

    private fun tooManyRequests(retry: Long): ResponseEntity<ProblemDetail> =
        ResponseEntity
            .status(HttpStatus.TOO_MANY_REQUESTS)
            .header("Retry-After", retry.toString())
            .body(problem(HttpStatus.TOO_MANY_REQUESTS, "TOO_MANY_REQUESTS"))

    private fun invalid(code: String): ResponseEntity<ProblemDetail> =
        ResponseEntity.badRequest().body(problem(HttpStatus.BAD_REQUEST, code))

    private fun problem(
        status: HttpStatus,
        code: String,
    ): ProblemDetail =
        ProblemDetail.forStatus(status).apply {
            setProperty("code", code)
            setProperty("traceId", UUID.randomUUID().toString())
        }

    private companion object {
        val emailPattern = Regex("[a-z0-9.!#\\$%&'*+/=?^_`{|}~-]+@[a-z0-9-]+(?:\\.[a-z0-9-]+)+")
    }
}

internal class CreateAccountRequest(
    val email: String?,
    val password: String?,
)

internal class VerifyEmailRequest(
    val email: String?,
    val code: String?,
)

internal class ResendEmailRequest(
    val email: String?,
)
