package io.github.yildizib.mirrorline.server.account.presentation

import io.github.yildizib.mirrorline.account.application.SignInResult
import io.github.yildizib.mirrorline.server.account.infrastructure.SignInTransactions
import jakarta.servlet.http.HttpServletRequest
import org.springframework.http.CacheControl
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RestController
import java.util.UUID

@RestController
internal class SignInController(
    private val signIn: SignInTransactions,
    private val attempts: SignInAttempts,
) {
    @PostMapping("/api/v1/accounts/sign-in")
    fun signIn(
        @RequestBody request: SignInRequest,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> {
        val email = accountEmail(request.email)
        val installation = request.installationId
        val password = request.password.orEmpty()
        if (email == null || installation == null || password.length !in 1..MAX_PASSWORD_LENGTH) {
            return rejected()
        }
        return authenticate(email, password, installation, servlet.remoteAddr)
    }

    private fun authenticate(
        email: String,
        password: String,
        installation: UUID,
        ip: String,
    ): ResponseEntity<*> {
        val retry = attempts.begin(email, ip)
        if (retry != null) return accountRetryAfter(retry)
        var accepted: Boolean? = null
        try {
            val result = signIn.signIn(email, password, installation.toString())
            accepted = result != SignInResult.Rejected
            return response(result)
        } finally {
            attempts.complete(email, ip, accepted)
        }
    }

    private fun response(result: SignInResult): ResponseEntity<*> =
        when (result) {
            is SignInResult.SignedIn -> {
                val session = result.credentials
                val body =
                    SignInResponse(
                        session.accessToken,
                        session.refreshToken,
                        session.accessExpiresAt.toString(),
                        session.refreshExpiresAt.toString(),
                    )
                ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(body)
            }

            SignInResult.Rejected -> {
                rejected()
            }

            SignInResult.PrimaryApprovalRequired -> {
                ResponseEntity
                    .status(HttpStatus.CONFLICT)
                    .body(accountProblem(HttpStatus.CONFLICT, "PRIMARY_APPROVAL_REQUIRED"))
            }
        }

    private fun rejected(): ResponseEntity<*> =
        ResponseEntity
            .status(HttpStatus.UNAUTHORIZED)
            .body(accountProblem(HttpStatus.UNAUTHORIZED, "SIGN_IN_REJECTED"))
}

internal class SignInRequest(
    val email: String?,
    val password: String?,
    val installationId: UUID?,
)

internal class SignInResponse(
    val accessToken: String,
    val refreshToken: String,
    val accessExpiresAt: String,
    val refreshExpiresAt: String,
)
