package io.github.yildizib.mirrorline.account.application

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class RegistrationServiceTest {
    private val store = RegistrationFixture()
    private var now = Instant.parse("2026-01-01T00:00:00Z")
    private val email = "account@example.test"
    private val service = RegistrationService(store, { "hashed" }, SequentialCodes()) { now }

    @Test
    fun `registration stages the password hash and exactly one verification mail`() {
        assertEquals(RegistrationResult.PasswordRejected, service.register(email, "invalid"))
        assertNull(store.registration)
        assertEquals(RegistrationResult.Accepted, service.register(email, "Good-123"))
        assertEquals(RegistrationResult.Accepted, service.register(email, "Good-456"))
        assertEquals("hashed", store.registration?.passwordHash)
        assertEquals(listOf("000001"), store.sentCodes)
    }

    @Test
    fun `resend invalidates the old code without resetting the attempt count`() {
        service.register(email, "Good-123")
        assertEquals(VerificationResult.Rejected, service.verify(email, "000000"))
        now += 59.seconds
        service.resend(email)
        assertEquals(listOf("000001"), store.sentCodes)
        now += 1.seconds
        service.resend(email)
        assertEquals(listOf("000001", "000002"), store.sentCodes)
        assertEquals(1, store.registration?.verification?.failedAttempts)
        assertEquals(VerificationResult.Rejected, service.verify(email, "000001"))
        assertEquals(VerificationResult.Verified, service.verify(email, "000002"))
        assertEquals(VerificationResult.Rejected, service.verify(email, "000002"))
    }

    @Test
    fun `expired and exhausted codes cannot verify`() {
        service.register(email, "Good-123")
        now += 10.minutes
        assertEquals(VerificationResult.Rejected, service.verify(email, "000001"))
        service.resend(email)

        repeat(5) {
            assertEquals(VerificationResult.Rejected, service.verify(email, "x"))
        }
        assertEquals(VerificationResult.Rejected, service.verify(email, "000002"))
        now += 1.minutes
        service.resend(email)
        assertEquals(listOf("000001", "000002"), store.sentCodes)
    }
}

private class SequentialCodes : VerificationCodes {
    private var sequence = 0

    override fun issue(email: String): IssuedVerificationCode {
        val code = (++sequence).toString().padStart(6, '0')
        return IssuedVerificationCode(code, "$email:$code")
    }

    override fun matches(
        email: String,
        candidate: String,
        digest: String,
    ): Boolean = "$email:$candidate" == digest
}

private class RegistrationFixture : RegistrationStore {
    var registration: PendingRegistration? = null
        private set
    val sentCodes = mutableListOf<String>()

    override fun create(
        registration: PendingRegistration,
        mail: VerificationMail,
    ) {
        if (this.registration == null) {
            this.registration = registration
            sentCodes += mail.code
        }
    }

    override fun updatePending(
        email: String,
        change: (VerificationState) -> VerificationChange,
    ): VerificationResult {
        val pending = registration?.takeIf { it.email == email } ?: return VerificationResult.Rejected
        return when (val result = change(pending.verification)) {
            VerificationChange.Keep -> {
                VerificationResult.Rejected
            }

            is VerificationChange.Update -> {
                registration = pending.copy(verification = result.state)
                result.mail?.let { sentCodes += it.code }
                VerificationResult.Rejected
            }

            is VerificationChange.Accepted -> {
                registration = null
                VerificationResult.Verified
            }
        }
    }
}
