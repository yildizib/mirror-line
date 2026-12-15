package io.github.yildizib.mirrorline.client.account.application

interface SessionGateway {
    suspend fun check(accessToken: String): SessionStatus

    suspend fun refresh(refreshToken: String): RestoreSession

    suspend fun revoke(refreshToken: String): SessionStatus
}

interface SessionStore {
    suspend fun read(): PrimarySession?

    suspend fun write(session: PrimarySession)

    suspend fun clear()
}

class SessionStorageException(
    cause: Throwable,
) : Exception("Device session storage failed.", cause)

enum class SessionStatus { Accepted, Rejected, Unavailable }

sealed interface RestoreSession {
    data class Active(
        val session: PrimarySession,
    ) : RestoreSession

    data object SignedOut : RestoreSession

    data object Unavailable : RestoreSession
}

class SessionLifecycle(
    private val gateway: SessionGateway,
    private val store: SessionStore,
) {
    suspend fun restore(): RestoreSession {
        val previous = store.read() ?: return RestoreSession.SignedOut
        return when (gateway.check(previous.accessToken)) {
            SessionStatus.Accepted -> RestoreSession.Active(previous)
            SessionStatus.Rejected -> replace(previous)
            SessionStatus.Unavailable -> RestoreSession.Unavailable
        }
    }

    suspend fun save(session: PrimarySession) = store.write(session)

    suspend fun signOut(session: PrimarySession): Boolean {
        if (gateway.revoke(session.refreshToken) == SessionStatus.Unavailable) return false
        store.clear()
        return true
    }

    private suspend fun replace(previous: PrimarySession): RestoreSession {
        val replacement = gateway.refresh(previous.refreshToken)
        when (replacement) {
            is RestoreSession.Active -> store.write(replacement.session)
            RestoreSession.SignedOut -> store.clear()
            RestoreSession.Unavailable -> Unit
        }
        return replacement
    }
}
