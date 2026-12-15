package io.github.yildizib.mirrorline.sms.application

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.SmsSlotConsent
import kotlin.time.Instant

data class SmsActionAccess(
    val scope: SmsActionScope,
    val consent: SourceConsent,
    val authority: PermissionAuthority,
    val slotConsent: SmsSlotConsent? = null,
    val activeSim: SmsSim? = null,
) {
    fun permits(
        operation: SmsOperation,
        header: DeliveryHeader,
        now: Instant,
    ): Boolean =
        scope == operation.scope && authority.role == DeviceRole.Primary &&
            header.expiresAt <= authority.validUntil && operation.matches(header, DeliveryPurpose.Action, now) &&
            authority.permits(operation.permission.sharingPermission, consent, now)

    fun permitsSim(action: SmsAction): Boolean =
        slotConsent?.permitsSource(action.operation.permission, action.sim, activeSim, consent) == true
}

interface SmsOperationStore {
    /**
     * Durably claim (scope, operation ID) as Pending in one atomic step, across callers and retries.
     * Another category using the same scope and ID must not claim it again.
     */
    fun claim(operation: SmsOperation): Boolean

    /** Return Unknown for absent operations or those with mismatched categories. */
    fun status(operation: SmsOperation): SmsActionStatus

    /** Persist the outcome for the claim; a terminal callback must not be overwritten by Pending. */
    fun record(
        operation: SmsOperation,
        status: SmsActionStatus,
    )
}

/**
 * Runs after the live transport has verified the signed envelope with trusted device keys.
 * The platform sender must submit at most once and report an ambiguous platform outcome as Uncertain.
 */
class SmsSourceActions(
    private val operations: SmsOperationStore,
    private val currentAccess: (SmsOperation, SmsSim?) -> SmsActionAccess?,
    private val replyOrigin: (SmsActionScope, String) -> SmsConversationKey?,
    private val send: (SmsOperation, SmsSim, String, String) -> SmsActionStatus,
    private val now: () -> Instant,
) {
    fun submit(
        header: DeliveryHeader,
        action: SmsAction,
    ): SmsActionStatus {
        val operation = action.operation
        val recipient = if (authorized(header, operation, action)) recipient(action) else null
        recipient ?: return SmsActionStatus.Rejected
        if (operations.claim(operation)) {
            val result =
                if (authorized(header, operation, action)) {
                    send(operation, action.sim, recipient, action.body)
                } else {
                    SmsActionStatus.Rejected
                }
            operations.record(operation, result)
        }
        return operations.status(operation)
    }

    /** A denied lookup reveals no operation result. */
    fun status(
        header: DeliveryHeader,
        operation: SmsOperation,
    ): SmsActionStatus? = if (authorized(header, operation)) operations.status(operation) else null

    fun sendSlots(
        header: DeliveryHeader,
        operation: SmsOperation,
        candidates: () -> List<SmsSim>,
    ): List<SmsSim>? {
        if (operation.permission != SmsPermission.Send || !authorized(header, operation)) return null
        return candidates().filter { sim ->
            val access = currentAccess(operation, sim)
            access != null && access.permits(operation, header, now()) &&
                access.slotConsent?.permitsSource(SmsPermission.Send, sim, access.activeSim, access.consent) == true
        }
    }

    private fun recipient(action: SmsAction): String? {
        val origin =
            (action.destination as? SmsDestination.Reply)?.let {
                replyOrigin(action.operation.scope, it.originalMessageId)
            }
        return action.recipient(origin)
    }

    private fun authorized(
        header: DeliveryHeader,
        operation: SmsOperation,
        action: SmsAction? = null,
    ): Boolean {
        val access = currentAccess(operation, action?.sim)
        return access != null && access.permits(operation, header, now()) &&
            (action == null || access.permitsSim(action))
    }
}
