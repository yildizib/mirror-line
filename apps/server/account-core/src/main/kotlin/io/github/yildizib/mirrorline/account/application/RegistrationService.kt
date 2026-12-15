package io.github.yildizib.mirrorline.account.application

import io.github.yildizib.mirrorline.account.domain.EmailVerificationPolicy
import io.github.yildizib.mirrorline.account.domain.RegistrationPasswordPolicy
import kotlin.time.Instant

class RegistrationService(
    private val registrations: RegistrationStore,
    private val passwords: RegistrationPasswordHasher,
    private val codes: VerificationCodes,
    private val now: () -> Instant,
) {
    fun register(
        email: String,
        password: String,
    ): RegistrationResult {
        if (!RegistrationPasswordPolicy.isValid(password)) return RegistrationResult.PasswordRejected

        val issuedAt = now()
        val code = codes.issue(email)
        val state = VerificationState(code.digest, listOf(issuedAt), failedAttempts = 0)
        registrations.create(
            PendingRegistration(email, passwords.hash(password), state),
            VerificationMail(code.value, issuedAt),
        )
        return RegistrationResult.Accepted
    }

    fun resend(email: String) {
        registrations.updatePending(email) { state ->
            val issuedAt = now()
            if (EmailVerificationPolicy.canReplace(state.failedAttempts, state.issuances, issuedAt)) {
                val code = codes.issue(email)
                val updated = state.copy(digest = code.digest, issuances = state.issuances + issuedAt)
                VerificationChange.Update(updated, VerificationMail(code.value, issuedAt))
            } else {
                VerificationChange.Keep
            }
        }
    }

    fun verify(
        email: String,
        code: String,
    ): VerificationResult =
        registrations.updatePending(email) { state ->
            val verifiedAt = now()
            if (!EmailVerificationPolicy.canVerify(state.issuedAt, state.failedAttempts, verifiedAt)) {
                VerificationChange.Keep
            } else if (EmailVerificationPolicy.hasValidCodeFormat(code) && codes.matches(email, code, state.digest)) {
                VerificationChange.Accepted(verifiedAt)
            } else {
                VerificationChange.Update(state.copy(failedAttempts = state.failedAttempts + 1))
            }
        }
}

sealed interface RegistrationResult {
    data object Accepted : RegistrationResult

    data object PasswordRejected : RegistrationResult
}

sealed interface VerificationResult {
    data object Verified : VerificationResult

    data object Rejected : VerificationResult
}
