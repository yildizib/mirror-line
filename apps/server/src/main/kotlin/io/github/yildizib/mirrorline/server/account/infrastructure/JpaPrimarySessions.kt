package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.ActiveSession
import io.github.yildizib.mirrorline.account.application.PrimarySessions
import io.github.yildizib.mirrorline.account.application.SessionHashes
import io.github.yildizib.mirrorline.account.application.SessionLifecycleStore
import io.github.yildizib.mirrorline.account.application.SessionTokenKind
import io.github.yildizib.mirrorline.account.application.SignInAccount
import jakarta.persistence.Entity
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table
import jakarta.persistence.Version
import org.hibernate.annotations.DynamicInsert
import org.hibernate.annotations.DynamicUpdate
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Query
import org.springframework.stereotype.Repository
import java.time.Clock
import java.time.Instant
import java.util.UUID
import kotlin.time.toJavaInstant
import kotlin.time.toKotlinInstant

@Entity
@Table(name = "device_session")
@DynamicInsert
@DynamicUpdate
internal class DeviceSessionRow(
    var accountId: Long,
    var installationId: UUID,
    var createdAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
    var accessHash: String = ""
    var refreshHash: String = ""
    var accessExpiresAt: Instant = Instant.EPOCH
    var refreshExpiresAt: Instant = Instant.EPOCH
    var updatedAt: Instant = createdAt
    var revokedAt: Instant? = null

    @Version
    var version: Long = 0
}

internal interface DeviceSessionRows : JpaRepository<DeviceSessionRow, Long> {
    fun findByAccountId(accountId: Long): DeviceSessionRow?

    @Query("select d.accountId from DeviceSessionRow d where d.accessHash = :hash")
    fun findAccountIdByAccessHash(hash: String): Long?

    @Query("select d.accountId from DeviceSessionRow d where d.refreshHash = :hash")
    fun findAccountIdByRefreshHash(hash: String): Long?
}

@Repository
internal class JpaPrimarySessions(
    private val accounts: AccountRows,
    private val sessions: DeviceSessionRows,
    private val clock: Clock,
) : PrimarySessions,
    SessionLifecycleStore {
    override fun findForSignIn(email: String): SignInAccount? {
        val account = accounts.findByEmail(email) ?: return null
        val installation = sessions.findByAccountId(account.id)?.installationId?.toString()
        val eligible = account.verifiedAt != null && account.deletedAt == null
        return SignInAccount(account.id, account.passwordHash, eligible, installation)
    }

    override fun replace(
        accountId: Long,
        installationId: String,
        hashes: SessionHashes,
    ) {
        val now = clock.instant()
        val row =
            sessions.findByAccountId(accountId) ?: DeviceSessionRow(accountId, UUID.fromString(installationId), now)
        row.applyHashes(hashes, now)
        sessions.save(row)
    }

    override fun lock(
        tokenHash: String,
        kind: SessionTokenKind,
    ): ActiveSession? {
        val accountId =
            when (kind) {
                SessionTokenKind.Access -> sessions.findAccountIdByAccessHash(tokenHash)
                SessionTokenKind.Refresh -> sessions.findAccountIdByRefreshHash(tokenHash)
            } ?: return null
        return lockedSession(accountId, tokenHash, kind)?.toActiveSession()
    }

    private fun DeviceSessionRow.toActiveSession(): ActiveSession {
        val hashes =
            SessionHashes(
                accessHash,
                refreshHash,
                accessExpiresAt.toKotlinInstant(),
                refreshExpiresAt.toKotlinInstant(),
            )
        return ActiveSession(accountId, hashes, revokedAt?.toKotlinInstant())
    }

    override fun rotate(
        accountId: Long,
        hashes: SessionHashes,
    ) {
        checkNotNull(sessions.findByAccountId(accountId)).applyHashes(hashes, clock.instant())
    }

    override fun revoke(
        accountId: Long,
        at: kotlin.time.Instant,
    ) {
        val row = checkNotNull(sessions.findByAccountId(accountId))
        row.revokedAt = at.toJavaInstant()
        row.updatedAt = at.toJavaInstant()
    }

    private fun lockedSession(
        accountId: Long,
        tokenHash: String,
        kind: SessionTokenKind,
    ): DeviceSessionRow? {
        val account = accounts.lockById(accountId)
        if (account == null || account.deletedAt != null) return null
        return sessions.findByAccountId(accountId)?.takeIf { row ->
            tokenHash == if (kind == SessionTokenKind.Access) row.accessHash else row.refreshHash
        }
    }

    private fun DeviceSessionRow.applyHashes(
        hashes: SessionHashes,
        updatedAt: Instant,
    ) {
        accessHash = hashes.access
        refreshHash = hashes.refresh
        accessExpiresAt = hashes.accessExpiresAt.toJavaInstant()
        refreshExpiresAt = hashes.refreshExpiresAt.toJavaInstant()
        revokedAt = null
        this.updatedAt = updatedAt
    }
}
