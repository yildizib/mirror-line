package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.client.pairing.presentation.VerifiedPrimarySmsTransport
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActionTransport
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActions
import io.github.yildizib.mirrorline.sms.application.SmsSendSlotsResult
import io.github.yildizib.mirrorline.sms.application.SmsSourceActions
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlin.time.Clock
import kotlin.time.Instant

internal fun AndroidLiveSmsCrypto.primaryTransport(
    delivery: VerifiedDeliveryLink,
    validUntil: Instant,
    context: Context,
): VerifiedPrimarySmsTransport {
    val link = LiveSmsLink(delivery, validUntil)
    val actions = SmsOnlineActions(AndroidLiveSmsPrimary(link, this, deviceUnlocked = context::smsDeviceUnlocked))
    return VerifiedPrimarySmsTransport(link.scope(asSource = false), actions)
}

internal class AndroidLiveSmsPrimary(
    private val link: LiveSmsLink,
    private val crypto: AndroidLiveSmsCrypto,
    private val http: LocalLiveSmsHttp = LocalLiveSmsHttp(),
    private val now: () -> Instant = Clock.System::now,
    private val deviceUnlocked: () -> Boolean = { true },
) : SmsOnlineActionTransport {
    override suspend fun submit(action: SmsAction): SmsActionResult {
        val payload = SmsActionJson.encodeCommand(action)
        return actionResult(action.operation, payload)
    }

    override suspend fun status(operation: SmsOperation): SmsActionResult {
        val payload = SmsActionJson.encodeLookup(operation)
        return actionResult(operation, payload)
    }

    override suspend fun sendSlots(operation: SmsOperation): SmsSendSlotsResult =
        exchange(
            operation,
            SmsActionJson.encodeSendSlotQuery(operation),
            SmsSendSlotsResult.Offline,
            SmsSendSlotsResult.Unavailable,
            SmsActionJson::decodeSendSlots,
        )

    private suspend fun actionResult(
        operation: SmsOperation,
        payload: ByteArray,
    ): SmsActionResult =
        exchange(
            operation,
            payload,
            SmsActionResult.Offline,
            SmsActionResult.Unavailable,
            SmsActionJson::decodeReport,
        )

    private suspend fun <T> exchange(
        operation: SmsOperation,
        payload: ByteArray,
        offline: T,
        unavailable: T,
        decode: (DeliveryHeader, ByteArray, Instant) -> T?,
    ): T {
        val envelope = crypto.seal(link, operation, DeliveryPurpose.Action, payload, now())
        if (envelope == null || !deviceUnlocked()) return unavailable
        return when (val response = http.exchange(link.delivery, envelope)) {
            LiveSmsResponse.Offline -> {
                offline
            }

            LiveSmsResponse.Unavailable -> {
                unavailable
            }

            is LiveSmsResponse.Report -> {
                val checkedAt = now()
                val opened = crypto.open(link, response.envelope, checkedAt)
                opened?.let { decode(response.envelope.header, it, checkedAt) } ?: unavailable
            }
        }
    }
}

internal class AndroidLiveSmsSource(
    private val actions: SmsSourceActions,
    private val crypto: AndroidLiveSmsCrypto,
    private val http: LocalLiveSmsHttp = LocalLiveSmsHttp(),
    private val now: () -> Instant = Clock.System::now,
    private val availableSendSims: () -> List<SmsSim> = { emptyList() },
) {
    /** Wait once while the Source is available, then refresh the verified link before using a request. */
    suspend fun receiveOnce(
        link: LiveSmsLink,
        refresh: suspend () -> LiveSmsLink?,
    ): LiveSmsWindow =
        when (val received = http.receive(link.delivery)) {
            LiveSmsReceive.Idle -> LiveSmsWindow.Idle
            LiveSmsReceive.Unavailable -> LiveSmsWindow.Unavailable
            is LiveSmsReceive.Request -> handle(link, received, refresh)
        }

    private suspend fun handle(
        link: LiveSmsLink,
        request: LiveSmsReceive.Request,
        refresh: suspend () -> LiveSmsLink?,
    ): LiveSmsWindow {
        currentCoroutineContext().ensureActive()
        val current = refresh()
        currentCoroutineContext().ensureActive()
        val sameSource = current?.scope(asSource = true) == link.scope(asSource = true)
        return if (current != null && sameSource && report(current, request)) {
            LiveSmsWindow.Reported
        } else {
            LiveSmsWindow.Unavailable
        }
    }

    private suspend fun report(
        link: LiveSmsLink,
        request: LiveSmsReceive.Request,
    ): Boolean {
        val result = evaluate(link, request.envelope)
        val response =
            result?.let {
                crypto.seal(link, it.operation, DeliveryPurpose.ActionResult, it.payload, now())
            }
        return response != null && http.report(link.delivery, request.exchange, response)
    }

    private suspend fun evaluate(
        link: LiveSmsLink,
        envelope: DeliveryEnvelope,
    ): LiveSmsReport? {
        val checkedAt = now()
        val payload = crypto.open(link, envelope, checkedAt) ?: return null
        currentCoroutineContext().ensureActive()
        val header = envelope.header
        val slotQuery = SmsActionJson.decodeSendSlotQuery(header, payload, checkedAt)
        return if (slotQuery != null) {
            listSlots(link, header, slotQuery)
        } else {
            actionReport(link, header, payload, checkedAt)
        }
    }

    private fun listSlots(
        link: LiveSmsLink,
        header: DeliveryHeader,
        operation: SmsOperation,
    ): LiveSmsReport? {
        if (!link.permits(operation, asSource = true)) return null
        return actions.sendSlots(header, operation, availableSendSims)?.let { sims ->
            LiveSmsReport(operation, SmsActionJson.encodeSendSlots(operation, sims))
        }
    }

    private fun actionReport(
        link: LiveSmsLink,
        header: DeliveryHeader,
        payload: ByteArray,
        checkedAt: Instant,
    ): LiveSmsReport? {
        val action = SmsActionJson.decodeCommand(header, payload, checkedAt)
        val operation = action?.operation ?: SmsActionJson.decodeLookup(header, payload, checkedAt)
        return operation?.takeIf { link.permits(it, asSource = true) }?.let { reference ->
            val status = if (action == null) actions.status(header, reference) else actions.submit(header, action)
            status?.let {
                val report = SmsActionResult.Reported(reference, it)
                LiveSmsReport(reference, SmsActionJson.encodeReport(report))
            }
        }
    }
}

internal enum class LiveSmsWindow { Idle, Reported, Unavailable }

private class LiveSmsReport(
    val operation: SmsOperation,
    val payload: ByteArray,
)
