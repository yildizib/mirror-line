package io.github.yildizib.mirrorline.sms.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import kotlin.time.Instant

private val actionId = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")
private val smsAddress = Regex("\\+?[0-9]{1,15}")

data class SmsActionScope(
    val challengeId: String,
    val primaryId: String,
    val sourceId: String,
    val generation: Long,
) {
    init {
        require(listOf(challengeId, primaryId, sourceId).all(actionId::matches))
        require(primaryId != sourceId && generation >= 0)
    }
}

/** The same reference is used for submission, status lookup and the Source's report. */
data class SmsOperation(
    val scope: SmsActionScope,
    val operationId: String,
    val permission: SmsPermission,
    val version: Int = VERSION,
) {
    init {
        require(actionId.matches(operationId) && permission != SmsPermission.View)
    }

    fun matches(
        header: DeliveryHeader,
        purpose: DeliveryPurpose,
        now: Instant,
    ): Boolean {
        val (sender, recipient) =
            when (purpose) {
                DeliveryPurpose.Action -> scope.primaryId to scope.sourceId
                DeliveryPurpose.ActionResult -> scope.sourceId to scope.primaryId
                DeliveryPurpose.Event -> return false
            }
        return version == VERSION && header.isValidAt(now) && header.purpose == purpose &&
            header.permission == permission.sharingPermission && header.authorityGeneration == scope.generation &&
            header.senderId == sender && header.recipientId == recipient
    }

    companion object {
        const val VERSION = 1
    }
}

sealed interface SmsDestination {
    val permission: SmsPermission

    data class Reply(
        val originalMessageId: String,
    ) : SmsDestination {
        init {
            require(actionId.matches(originalMessageId))
        }

        override val permission: SmsPermission get() = SmsPermission.Reply
    }

    data class New(
        val address: String,
    ) : SmsDestination {
        init {
            require(smsAddress.matches(address))
        }

        override val permission: SmsPermission get() = SmsPermission.Send

        companion object {
            fun parse(address: String): New? = address.takeIf(smsAddress::matches)?.let(::New)
        }
    }
}

data class SmsAction(
    val operation: SmsOperation,
    val sim: SmsSim,
    val destination: SmsDestination,
    val body: String,
) {
    init {
        require(operation.permission == destination.permission)
        require(body.isNotEmpty() && body.encodeToByteArray().size <= DeliveryEnvelope.MAX_PLAINTEXT_BYTES)
    }

    /** Reply destinations are resolved from Source's own record of the original incoming SMS. */
    fun recipient(origin: SmsConversationKey?): String? =
        when (destination) {
            is SmsDestination.New -> {
                destination.address
            }

            is SmsDestination.Reply -> {
                origin
                    ?.takeIf {
                        it.sourceId == operation.scope.sourceId && it.sim == sim && smsAddress.matches(it.peerAddress)
                    }?.peerAddress
            }
        }
}

enum class SmsActionStatus { Unknown, Rejected, Pending, Sent, Failed, Uncertain }

/**
 * Final outcome once every part of a multi-part SMS has reported. Failed means nothing was sent, so a
 * resend cannot duplicate text. If only some parts failed, the others may already be delivered, so the
 * outcome is Uncertain and must not be resent without a deliberate user choice.
 */
fun smsMultipartOutcome(
    parts: Int,
    failedParts: Int,
): SmsActionStatus {
    require(parts > 0 && failedParts in 0..parts) { "Invalid SMS part counts" }
    return when (failedParts) {
        0 -> SmsActionStatus.Sent
        parts -> SmsActionStatus.Failed
        else -> SmsActionStatus.Uncertain
    }
}
