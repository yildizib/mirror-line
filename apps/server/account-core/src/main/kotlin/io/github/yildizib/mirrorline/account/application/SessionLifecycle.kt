package io.github.yildizib.mirrorline.account.application

import kotlin.time.Instant

class SessionLifecycle(
    private val sessions: SessionLifecycleStore,
    private val tokens: SessionTokens,
    private val now: () -> Instant,
) {
    fun accepts(accessHash: String): Boolean {
        val record = sessions.lock(accessHash, SessionTokenKind.Access)
        return record != null && record.revokedAt == null && now() < record.hashes.accessExpiresAt
    }

    fun refresh(refreshHash: String): SessionCredentials? =
        withActiveRefresh(refreshHash) { record, time ->
            val issued = tokens.startAt(time)
            sessions.rotate(record.accountId, issued.hashes)
            issued.credentials
        }

    fun revoke(refreshHash: String): Boolean =
        withActiveRefresh(refreshHash) { record, time ->
            sessions.revoke(record.accountId, time)
            true
        } ?: false

    private fun <T> withActiveRefresh(
        refreshHash: String,
        change: (ActiveSession, Instant) -> T,
    ): T? {
        val record = sessions.lock(refreshHash, SessionTokenKind.Refresh) ?: return null
        val time = now()
        return if (record.revokedAt == null && time < record.hashes.refreshExpiresAt) change(record, time) else null
    }
}

enum class SessionTokenKind { Access, Refresh }

interface SessionLifecycleStore {
    fun lock(
        tokenHash: String,
        kind: SessionTokenKind,
    ): ActiveSession?

    fun rotate(
        accountId: Long,
        hashes: SessionHashes,
    )

    fun revoke(
        accountId: Long,
        at: Instant,
    )
}

class ActiveSession(
    val accountId: Long,
    val hashes: SessionHashes,
    val revokedAt: Instant?,
)
