package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.domain.AccountSecurityAction
import io.github.yildizib.mirrorline.account.domain.EmailVerificationPolicy
import org.springframework.stereotype.Component
import java.time.Clock
import java.time.Duration
import java.time.temporal.ChronoUnit
import kotlin.time.toKotlinInstant

@Component
internal class AccountSecurityChallenges(
    private val challenges: AccountSecurityChallengeRows,
    private val issuances: AccountSecurityIssuanceRows,
    private val cryptography: RegistrationCryptography,
    private val clock: Clock,
) {
    // The caller holds the account row lock until the challenge and mail commit.
    fun issue(
        account: AccountRow,
        action: AccountSecurityAction,
        target: String?,
    ) {
        val now = clock.instant().truncatedTo(ChronoUnit.MICROS)
        val cutoff = now.minus(Duration.ofHours(1))
        val history = issuances.findByAccountId(account.id).map { it.issuedAt.toKotlinInstant() }
        val challenge =
            challenges.findByAccountIdAndOperation(account.id, action.storageCode)
                ?: AccountSecurityChallengeRow(account.id, action.storageCode)
        val attempts = if (challenge.issuedAt <= cutoff) 0 else challenge.failedAttempts
        if (!EmailVerificationPolicy.canReplace(attempts, history, now.toKotlinInstant())) return
        challenge.issuedAt = now
        challenge.nextAttemptAt = now
        challenge.failedAttempts = attempts
        challenge.targetEmail = target
        challenge.consumed = false
        stageMail(challenge, account.email)
        challenges.save(challenge)
        issuances.deleteByAccountIdAndIssuedAtLessThanEqual(account.id, cutoff)
        issuances.save(AccountSecurityIssuanceRow(account.id, now))
    }

    private fun stageMail(
        challenge: AccountSecurityChallengeRow,
        email: String,
    ) {
        val scope = challenge.proofScope(email, CURRENT_ADDRESS_SLOT)
        val issued = cryptography.issue(scope)
        challenge.currentDigest = issued.digest
        challenge.currentMail = cryptography.encrypt(scope, issued.value)
        challenge.targetDigest = null
        challenge.targetMail = null
        challenge.targetEmail?.let { target ->
            val targetScope = challenge.proofScope(target, TARGET_ADDRESS_SLOT)
            val targetCode = cryptography.issue(targetScope)
            challenge.targetDigest = targetCode.digest
            challenge.targetMail = cryptography.encrypt(targetScope, targetCode.value)
        }
    }
}
