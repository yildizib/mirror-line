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
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.launch
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

internal class SmsDraftReply(
    val originalMessageId: String,
    val operations: SmsPendingOperations,
    val transport: suspend () -> VerifiedPrimarySmsTransport?,
)

internal class SmsComposeViewModel(
    private val key: SmsPendingKey,
    private val operations: SmsPendingOperations,
    private val drafts: SmsDraftStore? = null,
) : ViewModel() {
    var busy by mutableStateOf(true)
        private set
    var message by mutableStateOf<String?>(null)
        private set
    var sent by mutableStateOf(false)
        private set
    private var pending by mutableStateOf<PendingSmsOperation?>(null)
    private var ready = false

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

    fun resetCompletion() {
        if (sent) message = null
        sent = false
    }

    private fun exchange(
        resolve: suspend () -> VerifiedPrimarySmsTransport?,
        call: suspend (VerifiedPrimarySmsTransport) -> SmsActionResult,
    ) {
        if (busy) return
        busy = true
        message = null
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
        message =
            when (result) {
                SmsActionResult.Offline -> "Source is offline. Check status before trying again."
                SmsActionResult.Unavailable -> "SMS result is unavailable. Check status before trying again."
                is SmsActionResult.Reported -> report(result.status)
            }
    }

    private suspend fun report(status: SmsActionStatus): String =
        when (status) {
            SmsActionStatus.Sent -> confirmSent()
            SmsActionStatus.Rejected -> complete("Source rejected the SMS.")
            SmsActionStatus.Failed -> complete("Android did not confirm all SMS parts.")
            SmsActionStatus.Unknown -> complete("Source has no record of this operation.")
            SmsActionStatus.Pending -> "Waiting for Android to confirm the SMS."
            SmsActionStatus.Uncertain -> "The outcome is uncertain. Do not resend automatically."
        }

    private suspend fun confirmSent(): String {
        val digest = pending?.draftDigest
        if (digest != null && key.draft != null) {
            drafts?.clearIfDigestMatches(key.draft, digest)
        }
        val status = complete(if (key.draft == null) "SMS sent." else "Reply sent.")
        sent = true
        return status
    }

    private suspend fun complete(status: String): String {
        pending?.let { operations.finish(key, it.operation) }
        pending = null
        return status
    }
}

@OptIn(ExperimentalUuidApi::class)
internal fun VerifiedPrimarySmsTransport.operation(permission: SmsPermission): SmsOperation =
    SmsOperation(scope, Uuid.random().toString(), permission)
