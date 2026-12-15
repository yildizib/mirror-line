package io.github.yildizib.mirrorline.account.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class AccountSecurityPolicyTest {
    @Test
    fun `email change requires current password and codes to both addresses`() {
        val requirements = AccountSecurityPolicy.requirements(AccountSecurityAction.ChangeEmail)
        assertTrue(requirements.requiresCurrentPassword)
        assertEquals(setOf(AccountEmailProof.CurrentAddress, AccountEmailProof.NewAddress), requirements.emailProofs)
    }

    @Test
    fun `reset requires only the current address code while other actions also require the current password`() {
        val actions = AccountSecurityAction.entries - AccountSecurityAction.ChangeEmail
        actions.forEach { action ->
            val requirements = AccountSecurityPolicy.requirements(action)
            assertEquals(action != AccountSecurityAction.ResetPassword, requirements.requiresCurrentPassword)
            assertEquals(setOf(AccountEmailProof.CurrentAddress), requirements.emailProofs)
        }
    }

    @Test
    fun `account recovery ends at the thirty day boundary`() {
        val deletedAt = Instant.parse("2026-12-15T10:00:00Z")
        assertFalse(AccountSecurityPolicy.canRecover(deletedAt, deletedAt - 1.seconds))
        assertTrue(AccountSecurityPolicy.canRecover(deletedAt, deletedAt))
        assertTrue(AccountSecurityPolicy.canRecover(deletedAt, deletedAt + 30.days - 1.seconds))
        assertFalse(AccountSecurityPolicy.canRecover(deletedAt, deletedAt + 30.days))
        assertEquals(deletedAt, AccountSecurityPolicy.purgeCutoff(deletedAt + 30.days))
    }
}
