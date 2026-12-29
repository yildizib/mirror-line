package io.github.yildizib.mirrorline

import android.telephony.TelephonyManager
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

/** Shared call fixtures for the corrupt-row test classes. */
internal suspend fun callLink(
    keys: AndroidPairingKeys,
    recipients: AndroidRecipientKeys,
): VerifiedDeliveryLink {
    val fingerprint = checkNotNull(keys.fingerprint(keys.publicKey()))
    val primary = DeliveryDevice(newFixtureId(), newFixtureId(), 1, fingerprint)
    val source = primary.copy(deviceId = newFixtureId())
    return VerifiedDeliveryLink(
        "local-fixture",
        newFixtureId(),
        primary,
        recipients.proof(source).first,
        keys.publicKey(),
        SourceConsent(1, setOf(SharingPermission.ViewCalls)),
        1,
    )
}

internal fun observeCall(source: String): Pair<IncomingCallEvent, IncomingCallEvent> {
    val now = Clock.System.now()
    val observation = IncomingCallObservation(source, CallSim(0, newFixtureId()))
    assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now))
    assertNull(observation.update(TelephonyManager.CALL_STATE_IDLE, now))
    val ring = checkNotNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now))
    assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now))
    val ended = checkNotNull(observation.update(TelephonyManager.CALL_STATE_IDLE, now))
    assertEquals(IncomingCallState.Unknown, ended.state)
    return ring to ended
}

internal fun callDelivery(
    context: android.content.Context,
    store: AndroidCallStore,
    crypto: AndroidDeliveryCrypto,
    keys: AndroidPairingKeys,
    recipients: AndroidRecipientKeys,
    queue: LocalDeliveryQueue = LocalDeliveryQueue(),
): AndroidDeliveryEvents =
    AndroidDeliveryEvents(
        crypto,
        keys,
        recipients,
        AndroidDeliveryStore(context),
        AndroidSmsInbox(context),
        queue,
        AndroidSmsUpload(context, AndroidSmsOutbox(context), crypto, keys, queue),
        calls = AndroidCallDelivery(context, store, crypto, keys, queue),
    )

/** Seals a call event as a ViewCalls envelope addressed to the link's local device. */
internal suspend fun callEnvelope(
    crypto: AndroidDeliveryCrypto,
    keys: AndroidPairingKeys,
    recipients: AndroidRecipientKeys,
    link: VerifiedDeliveryLink,
    event: IncomingCallEvent,
    messageId: String,
): JSONObject {
    val payload = CallEventJson.encode(event)
    return sealedEnvelope(crypto, keys, recipients, link, messageId, SharingPermission.ViewCalls, payload)
}

/** Seals an SMS event as a ViewSms envelope addressed to the link's local device. */
internal suspend fun smsEnvelope(
    crypto: AndroidDeliveryCrypto,
    keys: AndroidPairingKeys,
    recipients: AndroidRecipientKeys,
    link: VerifiedDeliveryLink,
    event: SmsEvent,
    messageId: String,
): JSONObject {
    val payload = SmsEventJson.encode(event)
    return sealedEnvelope(crypto, keys, recipients, link, messageId, SharingPermission.ViewSms, payload)
}

private suspend fun sealedEnvelope(
    crypto: AndroidDeliveryCrypto,
    keys: AndroidPairingKeys,
    recipients: AndroidRecipientKeys,
    link: VerifiedDeliveryLink,
    messageId: String,
    permission: SharingPermission,
    payload: ByteArray,
): JSONObject {
    val encoded = recipients.proof(link.local).first.publicKey
    val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(encoded)
    val now = Clock.System.now()
    val header =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            messageId,
            link.peer.device.deviceId,
            link.local.deviceId,
            link.local.generation,
            keys.digest(key).toHexString(),
            now + 1.minutes,
            DeliveryPurpose.Event,
            permission,
        )
    return JSONObject().put("envelope", crypto.seal(header, key, payload, now).toDeliveryJson())
}

/** Stable across the call fixtures; the historyRowId format matches the call store's row id. */
internal fun historyRowId(event: IncomingCallEvent): String = "${event.call.callId}:${event.call.sim.activationId}"

private fun newFixtureId(): String = UUID.randomUUID().toString()
