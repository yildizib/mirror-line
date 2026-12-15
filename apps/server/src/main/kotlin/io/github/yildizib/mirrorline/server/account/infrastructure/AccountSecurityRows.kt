package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.domain.AccountSecurityAction
import jakarta.persistence.Entity
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table
import org.hibernate.annotations.DynamicInsert
import org.hibernate.annotations.DynamicUpdate
import org.springframework.data.domain.Pageable
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Query
import java.time.Instant

internal const val CURRENT_ADDRESS_SLOT = "current"
internal const val TARGET_ADDRESS_SLOT = "target"

@Entity
@Table(name = "account_security_challenge")
@DynamicInsert
@DynamicUpdate
internal class AccountSecurityChallengeRow(
    var accountId: Long,
    var operation: Short,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
    var targetEmail: String? = null
    var currentDigest: String = ""
    var targetDigest: String? = null
    var currentMail: String? = null
    var targetMail: String? = null
    var issuedAt: Instant = Instant.EPOCH
    var nextAttemptAt: Instant = Instant.EPOCH
    var failedAttempts: Int = 0
    var consumed: Boolean = false

    fun proofScope(
        address: String,
        slot: String,
    ): String = "account-security:$accountId:$operation:$issuedAt:$slot:$address"

    fun consume() {
        consumed = true
        discardMail()
    }

    fun discardMail() {
        currentMail = null
        targetMail = null
    }
}

@Entity
@Table(name = "account_security_issuance")
@DynamicInsert
internal class AccountSecurityIssuanceRow(
    var accountId: Long,
    var issuedAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
}

internal interface AccountSecurityChallengeRows : JpaRepository<AccountSecurityChallengeRow, Long> {
    fun findByAccountIdAndOperation(
        accountId: Long,
        operation: Short,
    ): AccountSecurityChallengeRow?

    fun findByAccountId(accountId: Long): List<AccountSecurityChallengeRow>

    @Query(
        """
        select c.id from AccountSecurityChallengeRow c
        where c.nextAttemptAt <= :now and (c.currentMail is not null or c.targetMail is not null)
        order by c.nextAttemptAt
        """,
    )
    fun findReady(
        now: Instant,
        page: Pageable,
    ): List<Long>

    @Query("select c.accountId from AccountSecurityChallengeRow c where c.id = :id")
    fun findAccountId(id: Long): Long?
}

internal interface AccountSecurityIssuanceRows : JpaRepository<AccountSecurityIssuanceRow, Long> {
    fun findByAccountId(accountId: Long): List<AccountSecurityIssuanceRow>

    fun deleteByAccountIdAndIssuedAtLessThanEqual(
        accountId: Long,
        cutoff: Instant,
    )
}

internal val AccountSecurityAction.storageCode: Short
    get() =
        when (this) {
            AccountSecurityAction.ResetPassword -> 1
            AccountSecurityAction.ChangePassword -> 2
            AccountSecurityAction.ChangeEmail -> 3
            AccountSecurityAction.DeleteAccount -> 4
            AccountSecurityAction.RecoverAccount -> 5
        }
