package io.github.yildizib.mirrorline.account.application

import kotlin.time.Instant

interface RegistrationStore {
    /** Insert only if email is unused. Persist the registration and its first mail together. */
    fun create(
        registration: PendingRegistration,
        mail: VerificationMail,
    )

    /** Lock the pending registration, apply its transition and commit any mail with the change. */
    fun updatePending(
        email: String,
        change: (VerificationState) -> VerificationChange,
    ): VerificationResult
}

data class PendingRegistration(
    val email: String,
    val passwordHash: String,
    val verification: VerificationState,
)

data class VerificationState(
    val digest: String,
    val issuances: List<Instant>,
    val failedAttempts: Int,
) {
    val issuedAt: Instant
        get() = issuances.last()
}

sealed interface VerificationChange {
    data object Keep : VerificationChange

    data class Update(
        val state: VerificationState,
        val mail: VerificationMail? = null,
    ) : VerificationChange

    data class Accepted(
        val verifiedAt: Instant,
    ) : VerificationChange
}

class VerificationMail(
    val code: String,
    val issuedAt: Instant,
)

fun interface RegistrationPasswordHasher {
    fun hash(password: String): String
}

interface VerificationCodes {
    fun issue(email: String): IssuedVerificationCode

    fun matches(
        email: String,
        candidate: String,
        digest: String,
    ): Boolean
}

class IssuedVerificationCode(
    val value: String,
    val digest: String,
)
