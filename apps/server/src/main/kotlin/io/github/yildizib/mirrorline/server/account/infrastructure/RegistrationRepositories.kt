package io.github.yildizib.mirrorline.server.account.infrastructure

import jakarta.persistence.LockModeType
import org.springframework.data.domain.Pageable
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Lock
import org.springframework.data.jpa.repository.Modifying
import org.springframework.data.jpa.repository.Query
import java.time.Instant

internal interface AccountRows : JpaRepository<AccountRow, Long> {
    fun existsByEmail(email: String): Boolean

    @Modifying
    @Query("delete from AccountRow a where a.deletedAt <= :cutoff")
    fun purgeDeletedBeforeOrAt(cutoff: Instant): Int

    @Modifying
    @Query(
        value = """
            INSERT INTO account (email, password_hash, verification_digest, created_at, updated_at)
            VALUES (:email, :passwordHash, :digest, :issuedAt, :issuedAt)
            ON CONFLICT (email) DO NOTHING
        """,
        nativeQuery = true,
    )
    fun insertPending(
        email: String,
        passwordHash: String,
        digest: String,
        issuedAt: Instant,
    ): Int

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    fun findByEmail(email: String): AccountRow?

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select a from AccountRow a where a.id = :id")
    fun lockById(id: Long): AccountRow?
}

internal interface EmailCodeIssuanceRows : JpaRepository<EmailCodeIssuanceRow, Long> {
    fun findByAccountIdOrderByIssuedAt(accountId: Long): List<EmailCodeIssuanceRow>

    fun deleteByAccountIdAndIssuedAtLessThanEqual(
        accountId: Long,
        oldestAllowed: Instant,
    )
}

internal interface VerificationMailRows : JpaRepository<VerificationMailRow, Long> {
    fun findByAccountId(accountId: Long): VerificationMailRow?

    fun deleteByAccountId(accountId: Long)

    @Query("select m.accountId from VerificationMailRow m where m.nextAttemptAt <= :now order by m.nextAttemptAt")
    fun findReady(
        now: Instant,
        page: Pageable,
    ): List<Long>
}
