package io.github.yildizib.mirrorline

import android.telephony.TelephonyManager
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import java.util.UUID
import kotlin.time.Clock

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
): AndroidDeliveryEvents {
    val queue = LocalDeliveryQueue()
    return AndroidDeliveryEvents(
        crypto,
        keys,
        recipients,
        AndroidDeliveryStore(context),
        AndroidSmsInbox(context),
        queue,
        AndroidSmsUpload(context, AndroidSmsOutbox(context), crypto, keys, queue),
        calls = AndroidCallDelivery(context, store, crypto, keys, queue),
    )
}

/** Stable across the call fixtures; the historyRowId format matches the call store's row id. */
internal fun historyRowId(event: IncomingCallEvent): String = "${event.call.callId}:${event.call.sim.activationId}"

private fun newFixtureId(): String = UUID.randomUUID().toString()
