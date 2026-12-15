package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.PendingRegistration
import io.github.yildizib.mirrorline.account.application.RegistrationStore
import io.github.yildizib.mirrorline.account.application.VerificationChange
import io.github.yildizib.mirrorline.account.application.VerificationMail
import io.github.yildizib.mirrorline.account.application.VerificationResult
import io.github.yildizib.mirrorline.account.application.VerificationState
import org.springframework.stereotype.Repository
import java.time.Clock
import java.time.Duration
import kotlin.time.toJavaInstant
import kotlin.time.toKotlinInstant

@Repository
internal class JpaRegistrationStore(
    private val accounts: AccountRows,
    private val issuances: EmailCodeIssuanceRows,
    private val mail: VerificationMailRows,
    private val cryptography: RegistrationCryptography,
    private val clock: Clock,
) : RegistrationStore {
    override fun create(
        registration: PendingRegistration,
        mail: VerificationMail,
    ) {
        val inserted =
            accounts.insertPending(
                registration.email,
                registration.passwordHash,
                registration.verification.digest,
                mail.issuedAt.toJavaInstant(),
            )
        if (inserted == 1) enqueue(checkNotNull(accounts.findByEmail(registration.email)), mail)
    }

    override fun updatePending(
        email: String,
        change: (VerificationState) -> VerificationChange,
    ): VerificationResult {
        val account =
            accounts.findByEmail(email)?.takeIf { it.verifiedAt == null } ?: return VerificationResult.Rejected
        val history = issuances.findByAccountIdOrderByIssuedAt(account.id).map { it.issuedAt.toKotlinInstant() }
        val state = VerificationState(account.verificationDigest, history, account.failedAttempts)
        return when (val update = change(state)) {
            VerificationChange.Keep -> {
                VerificationResult.Rejected
            }

            is VerificationChange.Update -> {
                account.failedAttempts = update.state.failedAttempts
                account.verificationDigest = update.state.digest
                account.updatedAt = clock.instant()
                update.mail?.let { enqueue(account, it) }
                VerificationResult.Rejected
            }

            is VerificationChange.Accepted -> {
                val verifiedAt = update.verifiedAt.toJavaInstant()
                account.verifiedAt = verifiedAt
                account.updatedAt = verifiedAt
                account.verificationDigest = ""
                mail.deleteByAccountId(account.id)
                issuances.deleteByAccountIdAndIssuedAtLessThanEqual(account.id, account.updatedAt)
                VerificationResult.Verified
            }
        }
    }

    private fun enqueue(
        account: AccountRow,
        draft: VerificationMail,
    ) {
        val issuedAt = draft.issuedAt.toJavaInstant()
        issuances.deleteByAccountIdAndIssuedAtLessThanEqual(account.id, issuedAt.minus(Duration.ofHours(1)))
        issuances.save(EmailCodeIssuanceRow(account.id, issuedAt))
        val encryptedCode = cryptography.encrypt(account.email, draft.code)
        val pending = mail.findByAccountId(account.id)
        if (pending == null) {
            mail.save(VerificationMailRow(account.id, encryptedCode, issuedAt, issuedAt))
        } else {
            pending.encryptedCode = encryptedCode
            pending.issuedAt = issuedAt
            pending.nextAttemptAt = issuedAt
        }
    }
}
