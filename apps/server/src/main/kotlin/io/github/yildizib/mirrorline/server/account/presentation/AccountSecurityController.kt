package io.github.yildizib.mirrorline.server.account.presentation

import io.github.yildizib.mirrorline.account.application.AccountSecurityConfirmation
import io.github.yildizib.mirrorline.account.application.AccountSecurityResult
import io.github.yildizib.mirrorline.account.domain.AccountSecurityAction
import io.github.yildizib.mirrorline.server.account.infrastructure.AccountSecurityTransactions
import jakarta.servlet.http.HttpServletRequest
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController

private const val CODE_LENGTH = 6

@RestController
@RequestMapping("/api/v1/accounts/security")
internal class AccountSecurityController(
    private val security: AccountSecurityTransactions,
    private val limits: RegistrationRequestLimits,
) {
    @PostMapping("/{operation}/code")
    fun issue(
        @PathVariable operation: String,
        @RequestBody body: SecurityCodeRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> {
        val target = securityTarget(operation, body.email, body.newEmail) ?: return rejected()
        val retry = limits.retryAfterSeconds(RegistrationOperation.IssueSecurityCode, servlet.remoteAddr, target.email)
        return if (retry == null) {
            security.issue(target.email, target.action, target.newEmail, bearerToken(authorization))
            ResponseEntity.accepted().build<Void>()
        } else {
            accountRetryAfter(retry)
        }
    }

    @PostMapping("/{operation}/confirm")
    fun confirm(
        @PathVariable operation: String,
        @RequestBody body: SecurityConfirmationRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
        servlet: HttpServletRequest,
    ): ResponseEntity<*> {
        val target =
            securityTarget(operation, body.email, body.newEmail)?.takeIf { body.hasValidLengths() }
                ?: return rejected()
        val retry = limits.retryAfterSeconds(RegistrationOperation.ConfirmSecurity, servlet.remoteAddr, target.email)
        return if (retry == null) apply(target, body, bearerToken(authorization)) else accountRetryAfter(retry)
    }

    private fun apply(
        target: SecurityTarget,
        body: SecurityConfirmationRequest,
        access: String?,
    ): ResponseEntity<*> {
        val request =
            AccountSecurityConfirmation(
                target.action,
                body.currentPassword,
                body.newPassword,
                target.newEmail,
                body.currentAddressCode,
                body.newAddressCode,
            )
        val result =
            try {
                security.confirm(target.email, request, access)
            } catch (failure: DataIntegrityViolationException) {
                if (failure.mostSpecificCause.message?.contains("\"account_email_key\"") != true) throw failure
                AccountSecurityResult.Rejected
            }
        return if (result == AccountSecurityResult.Applied) ResponseEntity.noContent().build<Void>() else rejected()
    }

    private fun rejected(): ResponseEntity<*> =
        ResponseEntity
            .badRequest()
            .body(accountProblem(HttpStatus.BAD_REQUEST, "ACCOUNT_SECURITY_REJECTED"))
}

private val securityActions =
    mapOf(
        "reset-password" to AccountSecurityAction.ResetPassword,
        "change-password" to AccountSecurityAction.ChangePassword,
        "change-email" to AccountSecurityAction.ChangeEmail,
        "delete" to AccountSecurityAction.DeleteAccount,
        "recover" to AccountSecurityAction.RecoverAccount,
    )

private fun securityTarget(
    operation: String,
    address: String?,
    target: String?,
): SecurityTarget? {
    val action = securityActions[operation]
    val email = accountEmail(address)
    val newEmail = accountEmail(target)
    val validTarget =
        if (action == AccountSecurityAction.ChangeEmail) newEmail != null && newEmail != email else target == null
    return if (action == null || email == null || !validTarget) null else SecurityTarget(action, email, newEmail)
}

private class SecurityTarget(
    val action: AccountSecurityAction,
    val email: String,
    val newEmail: String?,
)

internal class SecurityCodeRequest(
    val email: String?,
    val newEmail: String?,
)

internal class SecurityConfirmationRequest(
    val email: String?,
    val newEmail: String?,
    val currentPassword: String?,
    val newPassword: String?,
    val currentAddressCode: String?,
    val newAddressCode: String?,
) {
    fun hasValidLengths(): Boolean =
        listOfNotNull(currentPassword, newPassword).all { it.length <= MAX_PASSWORD_LENGTH } &&
            listOfNotNull(currentAddressCode, newAddressCode).all { it.length <= CODE_LENGTH }
}
