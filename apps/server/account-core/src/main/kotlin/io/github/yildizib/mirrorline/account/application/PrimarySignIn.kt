package io.github.yildizib.mirrorline.account.application

import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

class PrimarySignIn(
    private val sessions: PrimarySessions,
    private val passwords: PrimaryPasswordCheck,
    private val tokens: SessionTokens,
    private val now: () -> Instant,
) {
    fun signIn(
        email: String,
        password: String,
        installationId: String,
    ): SignInResult {
        val account = sessions.findForSignIn(email)
        val matches = passwords.matches(password, account?.passwordHash)
        if (!matches || account?.verified != true) return SignInResult.Rejected
        return if (account.primaryInstallationId != null && account.primaryInstallationId != installationId) {
            SignInResult.PrimaryApprovalRequired
        } else {
            startSession(account.id, installationId)
        }
    }

    private fun startSession(
        accountId: Long,
        installationId: String,
    ): SignInResult {
        val createdAt = now()
        val access = tokens.issue()
        val refresh = tokens.issue()
        val credentials = SessionCredentials(access.value, refresh.value, createdAt + 1.hours, createdAt + 90.days)
        sessions.replace(
            accountId,
            installationId,
            SessionHashes(access.hash, refresh.hash, credentials.accessExpiresAt, credentials.refreshExpiresAt),
        )
        return SignInResult.SignedIn(credentials)
    }
}

interface PrimarySessions {
    fun findForSignIn(email: String): SignInAccount?

    fun replace(
        accountId: Long,
        installationId: String,
        hashes: SessionHashes,
    )
}

fun interface PrimaryPasswordCheck {
    fun matches(
        password: String,
        passwordHash: String?,
    ): Boolean
}

fun interface SessionTokens {
    fun issue(): IssuedSessionToken
}

class IssuedSessionToken(
    val value: String,
    val hash: String,
)

class SignInAccount(
    val id: Long,
    val passwordHash: String,
    val verified: Boolean,
    val primaryInstallationId: String?,
)

class SessionHashes(
    val access: String,
    val refresh: String,
    val accessExpiresAt: Instant,
    val refreshExpiresAt: Instant,
)

class SessionCredentials(
    val accessToken: String,
    val refreshToken: String,
    val accessExpiresAt: Instant,
    val refreshExpiresAt: Instant,
)

sealed interface SignInResult {
    data class SignedIn(
        val credentials: SessionCredentials,
    ) : SignInResult

    data object Rejected : SignInResult

    data object PrimaryApprovalRequired : SignInResult
}
