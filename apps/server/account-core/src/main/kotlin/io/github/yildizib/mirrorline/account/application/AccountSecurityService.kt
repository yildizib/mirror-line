package io.github.yildizib.mirrorline.account.application

import io.github.yildizib.mirrorline.account.domain.AccountEmailProof
import io.github.yildizib.mirrorline.account.domain.AccountSecurityAction
import io.github.yildizib.mirrorline.account.domain.AccountSecurityPolicy
import io.github.yildizib.mirrorline.account.domain.RegistrationPasswordPolicy
import kotlin.time.Instant

class AccountSecurityService(
    private val accounts: AccountSecurityStore,
    private val checkPassword: PrimaryPasswordCheck,
    private val hashPassword: RegistrationPasswordHasher,
    private val now: () -> Instant,
) {
    fun confirm(
        email: String,
        request: AccountSecurityConfirmation,
    ): AccountSecurityResult =
        accounts.confirm(email, request) { account, proofs ->
            val time = now()
            if (canApply(account, request, proofs, time)) {
                update(request, time)
            } else {
                null
            }
        }

    private fun canApply(
        account: SecurityAccount,
        request: AccountSecurityConfirmation,
        proofs: Set<AccountEmailProof>,
        now: Instant,
    ): Boolean {
        val requirements = AccountSecurityPolicy.requirements(request.action)
        val validPassword =
            !requirements.requiresCurrentPassword ||
                checkPassword.matches(request.currentPassword.orEmpty(), account.passwordHash)
        return validPassword && proofs.containsAll(requirements.emailProofs) && account.allows(request.action, now)
    }

    private fun SecurityAccount.allows(
        action: AccountSecurityAction,
        now: Instant,
    ): Boolean =
        if (action == AccountSecurityAction.RecoverAccount) {
            deletedAt?.let { AccountSecurityPolicy.canRecover(it, now) } == true
        } else {
            verified && deletedAt == null
        }

    private fun update(
        request: AccountSecurityConfirmation,
        at: Instant,
    ): AccountSecurityUpdate? =
        when (request.action) {
            AccountSecurityAction.ResetPassword,
            AccountSecurityAction.ChangePassword,
            -> {
                val password = request.newPassword.orEmpty()
                if (RegistrationPasswordPolicy.isValid(password)) {
                    val revokeAuthority = request.action == AccountSecurityAction.ResetPassword
                    AccountSecurityUpdate.Password(hashPassword.hash(password), revokeAuthority)
                } else {
                    null
                }
            }

            AccountSecurityAction.ChangeEmail -> {
                request.newEmail?.let(AccountSecurityUpdate::Email)
            }

            AccountSecurityAction.DeleteAccount -> {
                AccountSecurityUpdate.Remove(at)
            }

            AccountSecurityAction.RecoverAccount -> {
                AccountSecurityUpdate.Restore
            }
        }
}

interface AccountSecurityStore {
    /**
     * Lock the account and challenge. Proofs must match the account, action and
     * target address. Persist failed attempts even on rejection. Apply a
     * successful update, consume its proofs and adjust authority atomically.
     */
    fun confirm(
        email: String,
        request: AccountSecurityConfirmation,
        update: (SecurityAccount, Set<AccountEmailProof>) -> AccountSecurityUpdate?,
    ): AccountSecurityResult
}

class AccountSecurityConfirmation(
    val action: AccountSecurityAction,
    val currentPassword: String? = null,
    val newPassword: String? = null,
    val newEmail: String? = null,
    val currentAddressCode: String? = null,
    val newAddressCode: String? = null,
)

class SecurityAccount(
    val passwordHash: String,
    val verified: Boolean,
    val deletedAt: Instant?,
)

sealed interface AccountSecurityUpdate {
    class Password(
        val hash: String,
        val revokeDeviceAuthority: Boolean,
    ) : AccountSecurityUpdate

    class Email(
        val address: String,
    ) : AccountSecurityUpdate

    class Remove(
        val at: Instant,
    ) : AccountSecurityUpdate

    data object Restore : AccountSecurityUpdate
}

enum class AccountSecurityResult { Applied, Rejected }
