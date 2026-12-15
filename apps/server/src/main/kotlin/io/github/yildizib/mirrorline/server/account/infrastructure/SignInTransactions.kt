package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.IssuedSessionToken
import io.github.yildizib.mirrorline.account.application.PrimaryPasswordCheck
import io.github.yildizib.mirrorline.account.application.PrimarySignIn
import io.github.yildizib.mirrorline.account.application.SessionTokens
import org.springframework.security.crypto.argon2.Argon2PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Clock
import java.util.Base64
import kotlin.time.toKotlinInstant

private const val TOKEN_BYTES = 32

@Service
@Transactional(readOnly = true)
internal class SignInTransactions(
    sessions: JpaPrimarySessions,
    encoder: Argon2PasswordEncoder,
    clock: Clock,
) {
    private val random = SecureRandom()
    private val dummyHash = checkNotNull(encoder.encode("invalid-account-placeholder"))
    private val passwords = PrimaryPasswordCheck { password, hash -> encoder.matches(password, hash ?: dummyHash) }
    private val signIn =
        PrimarySignIn(sessions, passwords, SessionTokens(::issue)) { clock.instant().toKotlinInstant() }

    @Transactional
    fun signIn(
        email: String,
        password: String,
        installation: String,
    ) = signIn.signIn(email, password, installation)

    private fun issue(): IssuedSessionToken {
        val bytes = ByteArray(TOKEN_BYTES).also(random::nextBytes)
        val value = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
        val hash = MessageDigest.getInstance("SHA-256").digest(value.encodeToByteArray())
        return IssuedSessionToken(value, Base64.getEncoder().encodeToString(hash))
    }
}
