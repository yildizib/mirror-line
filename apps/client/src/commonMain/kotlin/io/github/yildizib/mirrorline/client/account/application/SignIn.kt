package io.github.yildizib.mirrorline.client.account.application

fun interface SignIn {
    suspend fun signIn(
        email: String,
        password: String,
    ): SignInOutcome
}

sealed interface SignInOutcome {
    data class Accepted(
        val session: PrimarySession,
    ) : SignInOutcome

    data object Rejected : SignInOutcome

    data object ApprovalRequired : SignInOutcome

    data class RateLimited(
        val retryAfterSeconds: Long,
    ) : SignInOutcome

    data object Unavailable : SignInOutcome
}

class PrimarySession(
    val accessToken: String,
    val refreshToken: String,
)
