package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActionTransport
import io.github.yildizib.mirrorline.sms.application.SmsSourceActions
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import kotlin.time.Clock
import kotlin.time.Instant

internal class AndroidLiveSmsPrimary(
    private val link: LiveSmsLink,
    private val crypto: AndroidLiveSmsCrypto,
    private val http: LocalLiveSmsHttp = LocalLiveSmsHttp(),
    private val now: () -> Instant = Clock.System::now,
) : SmsOnlineActionTransport {
    override suspend fun submit(action: SmsAction): SmsActionResult {
        val payload = SmsActionJson.encodeCommand(action)
        return exchange(action.operation, payload)
    }

    override suspend fun status(operation: SmsOperation): SmsActionResult {
        val payload = SmsActionJson.encodeLookup(operation)
        return exchange(operation, payload)
    }

    private suspend fun exchange(
        operation: SmsOperation,
        payload: ByteArray,
    ): SmsActionResult {
        val envelope =
            crypto.seal(link, operation, DeliveryPurpose.Action, payload, now())
                ?: return SmsActionResult.Unavailable
        return when (val response = http.exchange(link.delivery, envelope)) {
            LiveSmsResponse.Offline -> SmsActionResult.Offline
            LiveSmsResponse.Unavailable -> SmsActionResult.Unavailable
            is LiveSmsResponse.Report -> decodeReport(response.envelope)
        }
    }

    private suspend fun decodeReport(envelope: DeliveryEnvelope): SmsActionResult {
        val checkedAt = now()
        val payload = crypto.open(link, envelope, checkedAt)
        return payload?.let { SmsActionJson.decodeReport(envelope.header, it, checkedAt) }
            ?: SmsActionResult.Unavailable
    }
}

internal class AndroidLiveSmsSource(
    private val actions: SmsSourceActions,
    private val crypto: AndroidLiveSmsCrypto,
    private val http: LocalLiveSmsHttp = LocalLiveSmsHttp(),
    private val now: () -> Instant = Clock.System::now,
) {
    /** Wait once while the Source is available, then refresh the verified link before using a request. */
    suspend fun receiveOnce(
        link: LiveSmsLink,
        refresh: suspend () -> LiveSmsLink?,
    ): Boolean {
        val request = http.receive(link.delivery)
        val current = request?.let { refresh() }
        return if (request != null && current != null &&
            current.scope(asSource = true) == link.scope(asSource = true)
        ) {
            report(current, request)
        } else {
            false
        }
    }

    private suspend fun report(
        link: LiveSmsLink,
        request: LiveSmsRequest,
    ): Boolean {
        val result = evaluate(link, request.envelope)
        val response =
            result?.let {
                crypto.seal(link, it.operation, DeliveryPurpose.ActionResult, SmsActionJson.encodeReport(it), now())
            }
        return response != null && http.report(link.delivery, request.exchange, response)
    }

    private suspend fun evaluate(
        link: LiveSmsLink,
        envelope: DeliveryEnvelope,
    ): SmsActionResult.Reported? {
        val checkedAt = now()
        val payload = crypto.open(link, envelope, checkedAt) ?: return null
        val header = envelope.header
        val action = SmsActionJson.decodeCommand(header, payload, checkedAt)
        val operation = action?.operation ?: SmsActionJson.decodeLookup(header, payload, checkedAt)
        return operation?.takeIf { link.permits(it, asSource = true) }?.let { reference ->
            val status = if (action == null) actions.status(header, reference) else actions.submit(header, action)
            status?.let { SmsActionResult.Reported(reference, it) }
        }
    }
}
