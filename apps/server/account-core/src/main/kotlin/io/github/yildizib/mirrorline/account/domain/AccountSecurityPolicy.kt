package io.github.yildizib.mirrorline.account.domain

import kotlin.time.Duration.Companion.days
import kotlin.time.Instant

enum class AccountSecurityAction {
    ResetPassword,
    ChangePassword,
    ChangeEmail,
    DeleteAccount,
    RecoverAccount,
}

enum class AccountEmailProof { CurrentAddress, NewAddress }

class AccountSecurityRequirements(
    val requiresCurrentPassword: Boolean,
    val emailProofs: Set<AccountEmailProof>,
)

object AccountSecurityPolicy {
    private val recoveryWindow = 30.days
    private val currentAddressProof = setOf(AccountEmailProof.CurrentAddress)

    fun requirements(action: AccountSecurityAction): AccountSecurityRequirements =
        when (action) {
            AccountSecurityAction.ResetPassword -> {
                AccountSecurityRequirements(false, currentAddressProof)
            }

            AccountSecurityAction.ChangePassword,
            AccountSecurityAction.DeleteAccount,
            AccountSecurityAction.RecoverAccount,
            -> {
                AccountSecurityRequirements(true, currentAddressProof)
            }

            AccountSecurityAction.ChangeEmail -> {
                AccountSecurityRequirements(true, currentAddressProof + AccountEmailProof.NewAddress)
            }
        }

    fun recoveryDeadline(deletedAt: Instant): Instant = deletedAt + recoveryWindow

    fun purgeCutoff(now: Instant): Instant = now - recoveryWindow

    fun canRecover(
        deletedAt: Instant,
        now: Instant,
    ): Boolean = now >= deletedAt && now < recoveryDeadline(deletedAt)
}
