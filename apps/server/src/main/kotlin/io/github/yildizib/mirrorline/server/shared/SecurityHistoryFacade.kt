package io.github.yildizib.mirrorline.server.shared

import org.springframework.stereotype.Service
import java.util.UUID

@Service
class SecurityHistoryFacade(
    private val history: SecurityHistoryRepository,
) {
    fun history(
        userId: UUID,
        limit: Int,
        before: Long?,
    ): List<SecurityEventView> = history.history(userId, limit, before)

    fun lastLogin(userId: UUID): LastLoginView = history.lastLogin(userId)
}
