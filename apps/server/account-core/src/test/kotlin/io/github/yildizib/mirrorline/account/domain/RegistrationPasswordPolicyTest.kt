package io.github.yildizib.mirrorline.account.domain

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class RegistrationPasswordPolicyTest {
    @Test
    fun `accepts both allowed separators at the minimum length`() {
        assertTrue(RegistrationPasswordPolicy.isValid("Abc-1234"))
        assertTrue(RegistrationPasswordPolicy.isValid("Abc_1234"))
    }

    @Test
    fun `rejects short passwords and passwords missing any required character group`() {
        listOf("Ab-1234", "abc-1234", "ABC-1234", "Abcd-efg", "Abcd1234").forEach {
            assertFalse(RegistrationPasswordPolicy.isValid(it))
        }
    }

    @Test
    fun `rejects characters outside the approved ASCII sets`() {
        listOf("Abc-123!", "Abc-12 3", "Abc-12é3", "Abc-12١3").forEach {
            assertFalse(RegistrationPasswordPolicy.isValid(it))
        }
    }
}
