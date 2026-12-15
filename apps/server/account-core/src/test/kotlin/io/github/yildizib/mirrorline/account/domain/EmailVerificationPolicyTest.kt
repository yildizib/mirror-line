package io.github.yildizib.mirrorline.account.domain

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class EmailVerificationPolicyTest {
    private val issuedAt = Instant.parse("2026-01-01T00:00:00Z")

    @Test
    fun `code has exactly six ASCII digits and preserves leading zeros`() {
        assertTrue(EmailVerificationPolicy.hasValidCodeFormat("012345"))
        listOf("12345", "1234567", "1a3456", "١٢٣٤٥٦").forEach {
            assertFalse(EmailVerificationPolicy.hasValidCodeFormat(it))
        }
    }

    @Test
    fun `verification expires after ten minutes or five failed attempts`() {
        assertTrue(EmailVerificationPolicy.canVerify(issuedAt, 4, issuedAt + 599.seconds))
        assertFalse(EmailVerificationPolicy.canVerify(issuedAt, 0, issuedAt + 10.minutes))
        assertFalse(EmailVerificationPolicy.canVerify(issuedAt, 5, issuedAt))
        assertFalse(EmailVerificationPolicy.canVerify(issuedAt, -1, issuedAt))
        assertFalse(EmailVerificationPolicy.canVerify(issuedAt, 0, issuedAt - 1.seconds))
    }

    @Test
    fun `resend requires sixty seconds and the rolling window allows five issues`() {
        val firstCode = listOf(issuedAt)
        assertTrue(EmailVerificationPolicy.canIssue(emptyList(), issuedAt))
        assertFalse(EmailVerificationPolicy.canIssue(firstCode, issuedAt + 59.seconds))
        assertTrue(EmailVerificationPolicy.canIssue(firstCode, issuedAt + 60.seconds))

        val fiveCodes = (0..4).map { issuedAt + it.minutes }
        assertFalse(EmailVerificationPolicy.canIssue(fiveCodes, issuedAt + 59.minutes))
        assertTrue(EmailVerificationPolicy.canIssue(fiveCodes, issuedAt + 1.hours))
    }
}
