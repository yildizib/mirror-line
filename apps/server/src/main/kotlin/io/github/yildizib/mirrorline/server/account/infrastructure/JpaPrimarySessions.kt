package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.PrimarySessions
import io.github.yildizib.mirrorline.account.application.SessionHashes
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
import org.springframework.stereotype.Repository
import java.time.Clock
import java.time.Instant
import java.util.UUID
import kotlin.time.toJavaInstant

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

    @Version
    var version: Long = 0
}

internal interface DeviceSessionRows : JpaRepository<DeviceSessionRow, Long> {
    fun findByAccountId(accountId: Long): DeviceSessionRow?
}

@Repository
internal class JpaPrimarySessions(
    private val accounts: AccountRows,
    private val sessions: DeviceSessionRows,
    private val clock: Clock,
) : PrimarySessions {
    override fun findForSignIn(email: String): SignInAccount? {
        val account = accounts.findByEmail(email) ?: return null
        val installation = sessions.findByAccountId(account.id)?.installationId?.toString()
        return SignInAccount(account.id, account.passwordHash, account.verifiedAt != null, installation)
    }

    override fun replace(
        accountId: Long,
        installationId: String,
        hashes: SessionHashes,
    ) {
        val now = clock.instant()
        val row =
            sessions.findByAccountId(accountId) ?: DeviceSessionRow(accountId, UUID.fromString(installationId), now)
        row.accessHash = hashes.access
        row.refreshHash = hashes.refresh
        row.accessExpiresAt = hashes.accessExpiresAt.toJavaInstant()
        row.refreshExpiresAt = hashes.refreshExpiresAt.toJavaInstant()
        row.updatedAt = now
        sessions.save(row)
    }
}
