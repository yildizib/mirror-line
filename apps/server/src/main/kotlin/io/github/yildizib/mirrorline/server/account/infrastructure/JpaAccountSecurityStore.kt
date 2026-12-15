package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.AccountSecurityConfirmation
import io.github.yildizib.mirrorline.account.application.AccountSecurityResult
import io.github.yildizib.mirrorline.account.application.AccountSecurityStore
import io.github.yildizib.mirrorline.account.application.AccountSecurityUpdate
import io.github.yildizib.mirrorline.account.application.SecurityAccount
import io.github.yildizib.mirrorline.account.domain.AccountEmailProof
import io.github.yildizib.mirrorline.account.domain.EmailVerificationPolicy
import org.springframework.stereotype.Repository
import java.time.Clock
import kotlin.time.toJavaInstant
import kotlin.time.toKotlinInstant

@Repository
internal class JpaAccountSecurityStore(
    private val accounts: AccountRows,
    private val challenges: AccountSecurityChallengeRows,
    private val sessions: DeviceSessionRows,
    private val cryptography: RegistrationCryptography,
    private val clock: Clock,
    private val notices: AccountSecurityNoticeRows,
) : AccountSecurityStore {
    override fun confirm(
        email: String,
        request: AccountSecurityConfirmation,
        update: (SecurityAccount, Set<AccountEmailProof>) -> AccountSecurityUpdate?,
    ): AccountSecurityResult {
        val account = accounts.findByEmail(email)
        val challenge = account?.let { challenges.findByAccountIdAndOperation(it.id, request.action.storageCode) }
        if (account == null || challenge == null || !isUsable(challenge, request)) return AccountSecurityResult.Rejected
        val proofs = proofs(account.email, challenge, request)
        val snapshot =
            SecurityAccount(account.passwordHash, account.verifiedAt != null, account.deletedAt?.toKotlinInstant())
        val result = update(snapshot, proofs)
        return if (result == null) {
            challenge.failedAttempts++
            AccountSecurityResult.Rejected
        } else {
            apply(account, result)
        }
    }

    private fun isUsable(
        challenge: AccountSecurityChallengeRow,
        request: AccountSecurityConfirmation,
    ): Boolean =
        !challenge.consumed && challenge.targetEmail == request.newEmail &&
            EmailVerificationPolicy.canVerify(
                challenge.issuedAt.toKotlinInstant(),
                challenge.failedAttempts,
                clock.instant().toKotlinInstant(),
            )

    private fun proofs(
        email: String,
        challenge: AccountSecurityChallengeRow,
        request: AccountSecurityConfirmation,
    ): Set<AccountEmailProof> =
        buildSet {
            val currentScope = challenge.proofScope(email, CURRENT_ADDRESS_SLOT)
            if (matches(currentScope, request.currentAddressCode, challenge.currentDigest)) {
                add(AccountEmailProof.CurrentAddress)
            }
            val target = challenge.targetEmail
            val targetDigest = challenge.targetDigest
            if (target != null && targetDigest != null) {
                val targetScope = challenge.proofScope(target, TARGET_ADDRESS_SLOT)
                if (matches(targetScope, request.newAddressCode, targetDigest)) add(AccountEmailProof.NewAddress)
            }
        }

    private fun matches(
        scope: String,
        candidate: String?,
        digest: String,
    ): Boolean {
        val code = candidate ?: return false
        return EmailVerificationPolicy.hasValidCodeFormat(code) && cryptography.matches(scope, code, digest)
    }

    private fun apply(
        account: AccountRow,
        update: AccountSecurityUpdate,
    ): AccountSecurityResult {
        val now = clock.instant()
        val session = sessions.findByAccountId(account.id)
        when (update) {
            is AccountSecurityUpdate.Password -> {
                account.passwordHash = update.hash
                if (update.revokeDeviceAuthority) {
                    account.authorityGeneration++
                    session?.let(sessions::delete)
                } else {
                    session?.revokeAt(now)
                }
                queueNotice(account.id, account.email, "Your MirrorLine account password was updated.")
            }

            is AccountSecurityUpdate.Email -> {
                queueNotice(account.id, account.email, "Your MirrorLine account email address changed.")
                queueNotice(account.id, update.address, "Your MirrorLine account email address changed.")
                account.email = update.address
                session?.revokeAt(now)
            }

            is AccountSecurityUpdate.Remove -> {
                account.deletedAt = update.at.toJavaInstant()
                account.authorityGeneration++
                session?.revokeAt(now)
                queueNotice(account.id, account.email, "Your account was disabled. You can recover it for 30 days.")
            }

            AccountSecurityUpdate.Restore -> {
                account.deletedAt = null
                account.authorityGeneration++
                session?.let(sessions::delete)
            }
        }
        account.updatedAt = now
        challenges.findByAccountId(account.id).forEach(AccountSecurityChallengeRow::consume)
        return AccountSecurityResult.Applied
    }

    private fun queueNotice(
        accountId: Long,
        recipient: String,
        message: String,
    ) {
        notices.save(AccountSecurityNoticeRow(accountId, recipient, message, clock.instant()))
    }

    private fun DeviceSessionRow.revokeAt(at: java.time.Instant) {
        revokedAt = at
        updatedAt = at
    }
}
