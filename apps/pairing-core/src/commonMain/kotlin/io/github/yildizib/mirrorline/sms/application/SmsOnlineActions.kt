package io.github.yildizib.mirrorline.sms.application

import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsSim

sealed interface SmsActionResult {
    /** Source was unreachable before submission. No command is retained. */
    data object Offline : SmsActionResult

    /** The exchange did not establish Source's result. */
    data object Unavailable : SmsActionResult

    /** The transport verified the signed Source status and its operation reference. */
    data class Reported(
        val operation: SmsOperation,
        val status: SmsActionStatus,
    ) : SmsActionResult
}

sealed interface SmsSendSlotsResult {
    data object Offline : SmsSendSlotsResult

    data object Unavailable : SmsSendSlotsResult

    data class Available(
        val operation: SmsOperation,
        val sims: List<SmsSim>,
    ) : SmsSendSlotsResult
}

interface SmsOnlineActionTransport {
    /** Attempt once on a live route; do not queue or retry. */
    suspend fun submit(action: SmsAction): SmsActionResult

    /** Query using only the operation reference; this message never carries an SMS body. */
    suspend fun status(operation: SmsOperation): SmsActionResult

    suspend fun sendSlots(operation: SmsOperation): SmsSendSlotsResult = SmsSendSlotsResult.Unavailable
}

class SmsOnlineActions(
    private val transport: SmsOnlineActionTransport,
) {
    suspend fun submit(action: SmsAction): SmsActionResult = transport.submit(action).forOperation(action.operation)

    suspend fun recover(operation: SmsOperation): SmsActionResult = transport.status(operation).forOperation(operation)

    suspend fun sendSlots(operation: SmsOperation): SmsSendSlotsResult {
        val result = transport.sendSlots(operation)
        return if (result is SmsSendSlotsResult.Available && result.operation != operation) {
            SmsSendSlotsResult.Unavailable
        } else {
            result
        }
    }
}

private fun SmsActionResult.forOperation(expected: SmsOperation): SmsActionResult =
    if (this is SmsActionResult.Reported && operation != expected) SmsActionResult.Unavailable else this
