package io.github.yildizib.mirrorline.account.application

import io.github.yildizib.mirrorline.account.domain.AccountEmailProof
import io.github.yildizib.mirrorline.account.domain.AccountSecurityAction
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Instant

class AccountSecurityServiceTest {
    private val email = "account@example.test"
    private val now = Instant.parse("2026-12-15T10:00:00Z")
    private val store = SecurityFixture()
    private val passwords = PrimaryPasswordCheck { raw, hash -> raw == "Current-1" && hash == "hash" }
    private val service = AccountSecurityService(store, passwords, { "new-hash" }) { now }

    @Test
    fun `password reset revokes device authority but a regular password change preserves it`() {
        val reset = AccountSecurityConfirmation(AccountSecurityAction.ResetPassword, newPassword = "New-1234")
        assertEquals(AccountSecurityResult.Applied, service.confirm(email, reset))
        val update = assertIs<AccountSecurityUpdate.Password>(store.applied)
        assertEquals("new-hash", update.hash)
        assertTrue(update.revokeDeviceAuthority)

        assertEquals(AccountSecurityResult.Rejected, service.confirm(email, reset.withNewPassword("short")))
        val change = AccountSecurityConfirmation(AccountSecurityAction.ChangePassword, "Current-1", "New-1234")
        assertEquals(AccountSecurityResult.Applied, service.confirm(email, change))
        assertFalse(assertIs<AccountSecurityUpdate.Password>(store.applied).revokeDeviceAuthority)
    }

    @Test
    fun `email change requires two address proofs and current password`() {
        val change =
            AccountSecurityConfirmation(
                AccountSecurityAction.ChangeEmail,
                "Current-1",
                newEmail = "new@example.test",
            )
        assertEquals(AccountSecurityResult.Rejected, service.confirm(email, change))
        store.proofs += AccountEmailProof.NewAddress
        assertEquals(AccountSecurityResult.Applied, service.confirm(email, change))
        assertEquals("new@example.test", assertIs<AccountSecurityUpdate.Email>(store.applied).address)
    }

    @Test
    fun `deleted account can only recover within the recovery window`() {
        val deletion = AccountSecurityConfirmation(AccountSecurityAction.DeleteAccount, "Current-1")
        val recovery = AccountSecurityConfirmation(AccountSecurityAction.RecoverAccount, "Current-1")
        assertEquals(AccountSecurityResult.Rejected, service.confirm(email, recovery))
        assertEquals(AccountSecurityResult.Applied, service.confirm(email, deletion))
        assertEquals(now, assertIs<AccountSecurityUpdate.Remove>(store.applied).at)

        store.account = SecurityAccount("hash", verified = true, deletedAt = now - 30.days)
        assertEquals(AccountSecurityResult.Rejected, service.confirm(email, recovery))
        store.account = SecurityAccount("hash", verified = true, deletedAt = now - 29.days)
        assertEquals(AccountSecurityResult.Rejected, service.confirm(email, deletion))
        assertEquals(AccountSecurityResult.Applied, service.confirm(email, recovery))
        assertEquals(AccountSecurityUpdate.Restore, store.applied)
    }

    private fun AccountSecurityConfirmation.withNewPassword(password: String): AccountSecurityConfirmation =
        AccountSecurityConfirmation(action, newPassword = password)
}

private class SecurityFixture : AccountSecurityStore {
    var account = SecurityAccount("hash", verified = true, deletedAt = null)
    var proofs = setOf(AccountEmailProof.CurrentAddress)
    var applied: AccountSecurityUpdate? = null
        private set

    override fun confirm(
        email: String,
        request: AccountSecurityConfirmation,
        update: (SecurityAccount, Set<AccountEmailProof>) -> AccountSecurityUpdate?,
    ): AccountSecurityResult {
        applied = update(account, proofs)
        return if (applied == null) AccountSecurityResult.Rejected else AccountSecurityResult.Applied
    }
}
