package io.github.yildizib.mirrorline.server.account.infrastructure

import org.springframework.stereotype.Component
import java.time.Clock
import java.util.UUID

@Component
internal class PrimaryPairingAccess(
    private val accounts: AccountRows,
    private val sessions: DeviceSessionRows,
    private val tokens: OpaqueSessionTokens,
    private val clock: Clock,
) {
    // Use inside the pairing transaction to serialize authorization with session revocation.
    fun lock(accessToken: String): PairingOwner? {
        val hash = tokens.hash(accessToken)
        val accountId = sessions.findAccountIdByAccessHash(hash)
        val account = accountId?.let(accounts::lockById)
        if (account == null || account.deletedAt != null || account.verifiedAt == null) return null
        val session = sessions.findByAccountId(account.id)
        val current =
            session?.takeIf { it.accessHash == hash && it.revokedAt == null && clock.instant() < it.accessExpiresAt }
        return current?.let { PairingOwner(account.id, it.installationId, account.authorityGeneration) }
    }

    fun generationIsCurrent(
        accountId: Long,
        generation: Long,
    ): Boolean =
        accounts
            .findById(accountId)
            .orElse(null)
            ?.let { it.verifiedAt != null && it.deletedAt == null && it.authorityGeneration == generation } == true

    fun lockCurrentGeneration(
        accountId: Long,
        generation: Long,
    ): Boolean {
        val account = accounts.lockById(accountId) ?: return false
        return account.verifiedAt != null && account.deletedAt == null && account.authorityGeneration == generation
    }

    // The caller holds the account lock obtained by lock().
    fun movePrimarySession(
        owner: PairingOwner,
        destination: UUID,
    ) {
        val session = checkNotNull(sessions.findByAccountId(owner.accountId))
        check(session.installationId == owner.installationId)
        session.installationId = destination
        session.revokedAt = clock.instant()
        session.updatedAt = checkNotNull(session.revokedAt)
    }
}

internal class PairingOwner(
    val accountId: Long,
    val installationId: UUID,
    val authorityGeneration: Long,
)
