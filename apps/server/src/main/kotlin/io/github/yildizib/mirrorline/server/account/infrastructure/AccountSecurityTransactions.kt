package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.AccountSecurityConfirmation
import io.github.yildizib.mirrorline.account.application.AccountSecurityResult
import io.github.yildizib.mirrorline.account.application.AccountSecurityService
import io.github.yildizib.mirrorline.account.domain.AccountSecurityAction
import io.github.yildizib.mirrorline.account.domain.AccountSecurityPolicy
import org.springframework.security.crypto.argon2.Argon2PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import kotlin.time.toKotlinInstant

@Service
@Transactional(readOnly = true)
internal class AccountSecurityTransactions(
    private val accounts: AccountRows,
    private val sessions: DeviceSessionRows,
    private val challenges: AccountSecurityChallenges,
    private val tokens: OpaqueSessionTokens,
    private val clock: Clock,
    store: JpaAccountSecurityStore,
    encoder: Argon2PasswordEncoder,
) {
    private val security =
        AccountSecurityService(store, encoder::matches, { checkNotNull(encoder.encode(it)) }) {
            clock.instant().toKotlinInstant()
        }

    @Transactional
    fun issue(
        email: String,
        action: AccountSecurityAction,
        target: String?,
        access: String?,
    ) {
        val account = accounts.findByEmail(email) ?: return
        if (eligible(account, action, access)) challenges.issue(account, action, target)
    }

    @Transactional
    fun confirm(
        email: String,
        request: AccountSecurityConfirmation,
        access: String?,
    ): AccountSecurityResult {
        val account = accounts.findByEmail(email) ?: return AccountSecurityResult.Rejected
        val targetUnavailable = request.newEmail?.let(accounts::existsByEmail) == true
        return if (targetUnavailable || !eligible(account, request.action, access)) {
            AccountSecurityResult.Rejected
        } else {
            security.confirm(email, request)
        }
    }

    private fun eligible(
        account: AccountRow,
        action: AccountSecurityAction,
        access: String?,
    ): Boolean =
        when (action) {
            AccountSecurityAction.ResetPassword -> account.verifiedAt != null && account.deletedAt == null
            AccountSecurityAction.RecoverAccount -> account.deletedAt?.let(::recoverable) == true
            else -> account.deletedAt == null && accepts(account.id, access)
        }

    private fun recoverable(deletedAt: java.time.Instant): Boolean =
        AccountSecurityPolicy.canRecover(deletedAt.toKotlinInstant(), clock.instant().toKotlinInstant())

    private fun accepts(
        accountId: Long,
        access: String?,
    ): Boolean {
        val session = sessions.findByAccountId(accountId)
        return session != null && access != null && session.revokedAt == null &&
            clock.instant() < session.accessExpiresAt && session.accessHash == tokens.hash(access)
    }
}
