package io.github.yildizib.mirrorline.server.shared

import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Propagation
import org.springframework.transaction.annotation.Transactional
import java.util.UUID

/**
 * Persists denied/failure evidence even when the enclosing business transaction rolls back.
 * V6 removes audit foreign keys: even uncommitted/locked identifiers are safe here.
 */
@Service
class FailureSecurityAuditService(
    private val audit: SecurityAuditPersistenceRepository,
) {
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    fun append(
        eventType: String,
        result: String,
        userId: UUID? = null,
        deviceId: UUID? = null,
        sessionId: UUID? = null,
        pairingSessionId: UUID? = null,
        correlationId: UUID? = null,
        failureCode: String? = null,
    ): Long =
        audit.append(
            eventType = eventType,
            result = result,
            userId = userId,
            deviceId = deviceId,
            sessionId = sessionId,
            pairingSessionId = pairingSessionId,
            correlationId = correlationId,
            failureCode = failureCode,
        )
}
