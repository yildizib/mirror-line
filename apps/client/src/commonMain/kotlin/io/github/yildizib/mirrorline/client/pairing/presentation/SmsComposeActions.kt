package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PendingSmsOperation
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftStore
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingOperations
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.sms_failed_nothing_sent
import io.github.yildizib.mirrorline.client.resources.sms_outcome_uncertain
import io.github.yildizib.mirrorline.client.resources.sms_send_again_released
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.launch
import org.jetbrains.compose.resources.StringResource
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

internal class SmsDraftReply(
    val originalMessageId: String,
    val operations: SmsPendingOperations,
    val transport: suspend () -> VerifiedPrimarySmsTransport?,
)

/** Unsent New SMS input, held in memory by the retained composer only; it is never written to storage or logs. */
internal class NewSmsFields(
    val target: NewSmsTarget?,
) {
    var number by mutableStateOf(target?.number.orEmpty())
    var body by mutableStateOf("")
    var sim by mutableStateOf<SmsSim?>(null)
}

/** Holds the fields for the current target and drops them when the target changes or the SMS is sent. */
internal class NewSmsDraft {
    private var current: NewSmsFields? = null

    fun fieldsFor(target: NewSmsTarget?): NewSmsFields =
        current?.takeIf { it.target == target } ?: NewSmsFields(target).also { current = it }

    fun clear() {
        current = null
    }
}

internal class SmsComposeViewModel(
    private val key: SmsPendingKey,
    private val operations: SmsPendingOperations,
    private val drafts: SmsDraftStore? = null,
) : ViewModel() {
    var busy by mutableStateOf(true)
        private set
    var message by mutableStateOf<String?>(null)
        private set

    /** Localized text for outcomes the user must act on; shown instead of [message] when set. */
    var notice by mutableStateOf<StringResource?>(null)
        private set
    var sent by mutableStateOf(false)
        private set
    var outcomeUncertain by mutableStateOf(false)
        private set
    private var pending by mutableStateOf<PendingSmsOperation?>(null)
    private var ready = false

    /** Survives recreation of the dialog or activity, because the composer is a retained view model. */
    val newSms = NewSmsDraft()

    val awaitingStatus: Boolean get() = pending != null

    init {
        viewModelScope.launch {
            try {
                pending = operations.load(key)
                ready = true
            } catch (_: PairingStorageException) {
                message = "Could not read the previous SMS operation."
            } finally {
                busy = false
            }
        }
    }

    fun canSend(text: String): Boolean =
        ready && !busy && !awaitingStatus && text.isNotEmpty() &&
            text.encodeToByteArray().size <= DeliveryEnvelope.MAX_PLAINTEXT_BYTES

    fun send(
        destination: SmsDestination,
        sim: SmsSim,
        text: String,
        resolve: suspend () -> VerifiedPrimarySmsTransport?,
    ) {
        if (!canSend(text)) return
        exchange(resolve) { transport ->
            val operation = transport.operation(destination.permission)
            val action = SmsAction(operation, sim, destination, text)
            submitClaimed(transport, action)
        }
    }

    private suspend fun submitClaimed(
        transport: VerifiedPrimarySmsTransport,
        action: SmsAction,
    ): SmsActionResult {
        val claimed = operations.claim(key, action.operation, action.body.takeIf { key.draft != null })
        pending = claimed ?: operations.load(key)
        return if (claimed == null) SmsActionResult.Unavailable else transport.actions.submit(action)
    }

    fun recover(resolve: suspend () -> VerifiedPrimarySmsTransport?) {
        val action = pending ?: return
        exchange(resolve) { transport ->
            if (transport.scope == action.operation.scope) {
                transport.actions.recover(action.operation)
            } else {
                SmsActionResult.Unavailable
            }
        }
    }

    /**
     * Deliberate user choice after the Source reported an uncertain outcome. The earlier operation is set
     * aside and the next send gets a new operation ID, so the text may be delivered twice.
     */
    fun allowResendAfterUncertainOutcome() {
        val earlier = pending
        if (!outcomeUncertain || busy || earlier == null) return
        busy = true
        viewModelScope.launch {
            try {
                complete()
                notice = Res.string.sms_send_again_released
            } catch (_: PairingStorageException) {
                message = "Could not update the protected SMS operation."
            } finally {
                busy = false
            }
        }
    }

    fun resetCompletion() {
        if (sent) message = null
        notice = null
        sent = false
    }

    private fun exchange(
        resolve: suspend () -> VerifiedPrimarySmsTransport?,
        call: suspend (VerifiedPrimarySmsTransport) -> SmsActionResult,
    ) {
        if (busy) return
        busy = true
        message = null
        notice = null
        viewModelScope.launch {
            try {
                val transport = resolve()
                if (transport == null) {
                    message = "SMS access could not be verified."
                } else {
                    showResult(call(transport))
                }
            } catch (_: PairingStorageException) {
                message = "Could not update the protected SMS operation."
            } finally {
                busy = false
            }
        }
    }

    private suspend fun showResult(result: SmsActionResult) {
        outcomeUncertain = false
        when (result) {
            SmsActionResult.Offline -> message = "Source is offline. Check status before trying again."
            SmsActionResult.Unavailable -> message = "SMS result is unavailable. Check status before trying again."
            is SmsActionResult.Reported -> report(result.status)
        }
    }

    private suspend fun report(status: SmsActionStatus) {
        when (status) {
            SmsActionStatus.Sent -> {
                confirmSent()
            }

            SmsActionStatus.Rejected -> {
                message = complete("Source rejected the SMS.")
            }

            SmsActionStatus.Failed -> {
                complete()
                notice = Res.string.sms_failed_nothing_sent
            }

            SmsActionStatus.Unknown -> {
                message = complete("Source has no record of this operation.")
            }

            SmsActionStatus.Pending -> {
                message = "Waiting for Android to confirm the SMS."
            }

            SmsActionStatus.Uncertain -> {
                outcomeUncertain = true
                notice = Res.string.sms_outcome_uncertain
            }
        }
    }

    private suspend fun confirmSent() {
        val digest = pending?.draftDigest
        if (digest != null && key.draft != null) {
            drafts?.clearIfDigestMatches(key.draft, digest)
        }
        message = complete(if (key.draft == null) "SMS sent." else "Reply sent.")
        sent = true
        newSms.clear()
    }

    private suspend fun complete(status: String? = null): String? {
        pending?.let { operations.finish(key, it.operation) }
        pending = null
        outcomeUncertain = false
        return status
    }
}

@OptIn(ExperimentalUuidApi::class)
internal fun VerifiedPrimarySmsTransport.operation(permission: SmsPermission): SmsOperation =
    SmsOperation(scope, Uuid.random().toString(), permission)
