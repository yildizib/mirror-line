package io.github.yildizib.mirrorline

import android.content.Context
import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.application.SmsActionAccess
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActions
import io.github.yildizib.mirrorline.sms.application.SmsSourceActions
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.SmsSlotConsent
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

private const val LIVE_FIXTURE = "phase5-live-sms.json"
private const val LIVE_FIXTURE_DATABASE = "sms-live-route-fixture.db"

class LiveSmsRouteFixtureTest {
    @Test
    fun verifiesLiveSmsRoute() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val args = InstrumentationRegistry.getArguments()
        val stage = args.getString("liveSmsFixture")
        assumeTrue("Requires paired API 37 Source and Primary emulators.", stage != null)
        val fixture = LiveSmsRouteFixture(instrumentation.targetContext)
        runBlocking {
            when (stage) {
                "prepare", "restore" -> {
                    fixture.configure(enable = stage == "prepare")
                }

                "grantForeground", "revokeForeground" -> {
                    fixture.foregroundGrant(enable = stage == "grantForeground")
                }

                "callRing", "callEnd", "callStaleSim" -> {
                    fixture.sendCall(stage)
                }

                "idle", "serve" -> {
                    fixture.source(checkNotNull(args.getString("operationId")), idle = stage == "idle")
                }

                "offline", "recover" -> {
                    val operationId = checkNotNull(args.getString("operationId"))
                    fixture.primary(operationId, offline = stage == "offline")
                }

                "sendMultipart", "sendWithoutGrant", "lookupMultipart", "backgroundMultipart" -> {
                    fixture.multipartPrimary(checkNotNull(args.getString("operationId")), stage)
                }

                "acceptMultipart", "denyMultipart", "serveMultipartLookup" -> {
                    fixture.multipartSource(checkNotNull(args.getString("operationId")), stage)
                }

                else -> {
                    error("Unrecognized live SMS fixture stage.")
                }
            }
        }
    }
}

private class LiveSmsRouteFixture(
    private val context: Context,
) {
    private val keys = AndroidPairingKeys(context)
    private val deliveryCrypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, deliveryCrypto)
    private val crypto = AndroidLiveSmsCrypto(keys, deliveryCrypto, recipients)
    private val pairing = LocalPairingApi(keys)
    private val trust = PairingTrust(keys, Clock.System::now)
    private val directory = LocalDeliveryKeys(recipients)
    private val file get() = File(context.filesDir, LIVE_FIXTURE)
    private val permission = SmsPermission.Send.sharingPermission

    suspend fun sendCall(stage: String) {
        val link = sourceLink().delivery
        val scope = CallCaptureScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
        val active = currentSim()
        val current = CallSim(active.slot, active.activationId)
        val stale = stage == "callStaleSim"
        val sim = if (stale) current.copy(activationId = UUID.randomUUID().toString()) else current
        val callId = if (stale) UUID.randomUUID().toString() else CALL_FIXTURE_ID
        val ended = stage == "callEnd" || stale
        val now = Clock.System.now()
        val event =
            IncomingCallEvent(
                IncomingCallId(link.local.deviceId, callId, sim),
                if (ended) 1 else 0,
                now,
                if (ended) IncomingCallState.Unknown else IncomingCallState.Ringing,
                if (stale) "+12025550198" else "+12025550199",
            )
        AndroidCallStore(context).use { store ->
            // The mismatched activation represents an old signed record retained by Primary.
            store.grant(scope, sim, true)
            try {
                store.capture(scope, event, (now + 2.minutes).toEpochMilliseconds())
                val delivery = AndroidCallDelivery(context, store, deliveryCrypto, keys, LocalDeliveryQueue()) { sim }
                assertEquals(1, delivery.send(link).value())
            } finally {
                store.grant(scope, sim, false)
            }
        }
    }

    suspend fun configure(enable: Boolean) {
        val snapshot = sourceSnapshot()
        val consent = snapshot.consent
        val challenge = snapshot.link.offer.offer.challengeId
        val saved = file.takeIf { it.exists() }?.let { JSONObject(it.readText()) }
        val original =
            saved?.takeIf { it.getString("challenge") == challenge }?.getBoolean("sendWasOn")
                ?: (permission in consent.permissions)
        val permissions = if (enable || original) consent.permissions + permission else consent.permissions - permission
        if (permissions != consent.permissions) {
            val next = consent.copy(revision = consent.revision + 1, permissions = permissions)
            val exchange = snapshot.link.exchange
            val signed = keys.sign(PairingEncoding.sourceConsent(exchange.transcript, exchange.revision, next))
            pairing.updateSourceConsent(snapshot.link.offer, next, signed).value()
        }
        if (enable) {
            val sim = currentSim()
            file.writeText(
                JSONObject()
                    .put("challenge", challenge)
                    .put("slot", sim.slot)
                    .put("activation", sim.activationId)
                    .put("sendWasOn", original)
                    .toString(),
            )
        } else {
            file.delete()
        }
    }

    suspend fun primary(
        operationId: String,
        offline: Boolean,
    ) {
        val fixture = JSONObject(file.readText())
        val link = primaryLink(fixture.getString("challenge"))
        val operation = SmsOperation(link.scope(asSource = false), operationId, SmsPermission.Send)
        val primary = SmsOnlineActions(AndroidLiveSmsPrimary(link, crypto))
        if (offline) {
            val sim = SmsSim(fixture.getInt("slot"), fixture.getString("activation"))
            val action = SmsAction(operation, sim, SmsDestination.New("+12025550192"), "Live route fixture")
            assertEquals(SmsActionResult.Offline, primary.submit(action))
        } else {
            var result: SmsActionResult = SmsActionResult.Offline
            repeat(20) {
                if (result == SmsActionResult.Offline) {
                    result = primary.recover(operation)
                    if (result == SmsActionResult.Offline) delay(150)
                }
            }
            assertEquals(SmsActionResult.Reported(operation, SmsActionStatus.Unknown), result)
        }
    }

    suspend fun source(
        operationId: String,
        idle: Boolean,
    ) {
        var live = sourceLink()
        val operation = SmsOperation(live.scope(asSource = true), operationId, SmsPermission.Send)
        AndroidSmsOperationStore(context, LIVE_FIXTURE_DATABASE).use { store ->
            val actions =
                SmsSourceActions(
                    store,
                    { _, _ -> sourceAccess(live) },
                    { _, _ -> null },
                    { _, _, _, _ -> error("An offline SMS command reached the sender.") },
                    Clock.System::now,
                )
            val listener = AndroidLiveSmsSource(actions, crypto)
            val received =
                listener.receiveOnce(live) {
                    sourceLink().also { live = it }
                }
            val expected = if (idle) LiveSmsWindow.Idle else LiveSmsWindow.Reported
            assertEquals(expected, received)
            assertEquals(SmsActionStatus.Unknown, store.status(operation))
        }
    }

    suspend fun multipartPrimary(
        operationId: String,
        stage: String,
    ) {
        val fixture = JSONObject(file.readText())
        val link = primaryLink(fixture.getString("challenge"))
        val reference = SmsOperation(link.scope(asSource = false), operationId, SmsPermission.Send)
        val primary = SmsOnlineActions(AndroidLiveSmsPrimary(link, crypto))
        if (stage == "lookupMultipart") {
            assertEquals(SmsActionResult.Reported(reference, SmsActionStatus.Sent), primary.recover(reference))
        } else {
            val sim = SmsSim(fixture.getInt("slot"), fixture.getString("activation"))
            val body = "MirrorLine ${operationId.takeLast(8)} " + "Türkçe 🙂 ".repeat(32)
            val action = SmsAction(reference, sim, SmsDestination.New("15555215566"), body)
            val result = primary.submit(action)
            when (stage) {
                "sendWithoutGrant" -> {
                    val rejected = SmsActionResult.Reported(reference, SmsActionStatus.Rejected)
                    assertEquals(rejected, result)
                }

                "backgroundMultipart" -> {
                    assertEquals(SmsActionResult.Offline, result)
                }

                else -> {
                    assertPlatformAccepted(reference, result)
                }
            }
        }
    }

    private fun assertPlatformAccepted(
        reference: SmsOperation,
        result: SmsActionResult,
    ) {
        assertTrue(
            "Expected platform admission or completion, got $result.",
            result == SmsActionResult.Reported(reference, SmsActionStatus.Pending) ||
                result == SmsActionResult.Reported(reference, SmsActionStatus.Sent),
        )
    }

    suspend fun multipartSource(
        operationId: String,
        stage: String,
    ) {
        val live = sourceLink()
        val reference = SmsOperation(live.scope(asSource = true), operationId, SmsPermission.Send)
        val consent = live.delivery.consent
        val grant = SmsGrantScope(live.delivery.challengeId, consent.revision, live.delivery.lifecycleRevision)
        val sim = currentSim()
        val grantSend = stage == "acceptMultipart"
        AndroidSmsOutbox(context).use { outbox ->
            assertFalse(SmsPermission.Send in outbox.actionConsent(grant, sim.slot).grants)
            if (grantSend) outbox.setActionGrant(grant, sim.slot, SmsPermission.Send, true)
            try {
                emit("waitingForSms", 1)
                val handler = AndroidSmsSourceHandler(context, crypto)
                var received = false
                repeat(3) {
                    if (!received) received = handler.receiveOnce(live) { sourceLink() } == LiveSmsWindow.Reported
                }
                assertTrue(received)
                verifyMultipartOutcome(reference, stage)
            } finally {
                if (grantSend) outbox.setActionGrant(grant, sim.slot, SmsPermission.Send, false)
            }
        }
    }

    suspend fun foregroundGrant(enable: Boolean) {
        val snapshot = sourceSnapshot()
        val grant =
            SmsGrantScope(
                snapshot.link.offer.offer.challengeId,
                snapshot.consent.revision,
                snapshot.transition.revision,
            )
        val slot = currentSim().slot
        val fixture = JSONObject(file.readText())
        AndroidSmsOutbox(context).use { outbox ->
            if (enable) {
                assertFalse(SmsPermission.Send in outbox.actionConsent(grant, slot).grants)
                fixture.put("foregroundGrant", true)
                file.writeText(fixture.toString())
                outbox.setActionGrant(grant, slot, SmsPermission.Send, true)
            } else if (fixture.optBoolean("foregroundGrant")) {
                outbox.setActionGrant(grant, slot, SmsPermission.Send, false)
            }
        }
    }

    private suspend fun verifyMultipartOutcome(
        reference: SmsOperation,
        stage: String,
    ) {
        AndroidSmsOperationStore(context).use { store ->
            if (stage == "acceptMultipart") {
                withTimeout(15_000) {
                    while (store.status(reference) == SmsActionStatus.Pending) delay(100)
                }
            }
            if (stage == "denyMultipart") {
                assertEquals(SmsActionStatus.Unknown, store.status(reference))
            } else {
                assertEquals(SmsActionStatus.Sent, store.status(reference))
                store.readableDatabase
                    .rawQuery(
                        "SELECT count(*), sum(sent) FROM sms_operation_part WHERE operation_key = ?",
                        arrayOf(reference.callbackKey()),
                    ).use { parts ->
                        assertTrue(parts.moveToFirst())
                        val count = parts.getInt(0)
                        assertTrue("Android must divide the fixture message into multiple parts.", count > 1)
                        assertEquals(count, parts.getInt(1))
                        emit("successfulSmsParts", count)
                    }
            }
        }
    }

    private fun sourceAccess(live: LiveSmsLink): SmsActionAccess {
        val sim = currentSim()
        val consent = live.delivery.consent
        val authority = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, consent.revision, live.validUntil)
        return SmsActionAccess(
            live.scope(asSource = true),
            consent,
            authority,
            SmsSlotConsent(sim.slot, setOf(SmsPermission.Send)),
            sim,
        )
    }

    private fun currentSim(): SmsSim {
        val active = AndroidSmsSubscriptions(context).active().single()
        return AndroidSmsOutbox(context).use { it.activate(active) }
    }

    private suspend fun sourceSnapshot(): SourceLinkSnapshot =
        AndroidDeliveryStore(context).use { store ->
            val saved = AndroidPairingAuthorityStore(context, keys, recipients, store)
            val snapshot = SourceLinkVerification(pairing, keys, saved, trust).read(checkNotNull(saved.load())).value()
            assertEquals(LinkStatus.Active, snapshot.transition.status)
            snapshot
        }

    private suspend fun sourceLink(): LiveSmsLink {
        val snapshot = sourceSnapshot()
        val linked = snapshot.link
        val challenge = linked.offer.offer.challengeId
        val credential = linked.offer.credential
        val binding = delivery(credential, challenge, asSource = true, snapshot.primarySigningKey)
        val verified = binding.copy(consent = snapshot.consent, lifecycleRevision = snapshot.transition.revision)
        return LiveSmsLink(verified, linked.approval.validUntil)
    }

    private suspend fun primaryLink(challenge: String): LiveSmsLink {
        val token = checkNotNull(AndroidSessionStore(context).read()).accessToken
        val progress = pairing.primaryProgress(token, challenge).value()
        val exchange = checkNotNull(progress.exchange)
        val approval = checkNotNull(progress.approval)
        assertTrue(trust.hasSourceProof(exchange))
        assertTrue(trust.verifyLinked(exchange, approval))
        val consent = checkNotNull(trust.verifiedConsent(exchange, progress.consent))
        val binding = delivery(token, challenge, asSource = false, exchange.sourcePublicKey)
        return LiveSmsLink(binding.copy(consent = consent), approval.validUntil)
    }

    private suspend fun delivery(
        credential: String,
        challenge: String,
        asSource: Boolean,
        signing: String,
    ): VerifiedDeliveryLink {
        val device = directory.register(credential, challenge.takeIf { asSource }).value()
        val peer = directory.peer(credential, challenge, asSource).value()
        assertEquals(device.accountId, peer.binding.device.accountId)
        assertEquals(device.generation, peer.binding.device.generation)
        assertEquals(keys.fingerprint(signing), peer.binding.device.signingKeyId)
        assertTrue(keys.verify(signing, peer.binding.signedBytes(), peer.signature))
        return VerifiedDeliveryLink(
            credential,
            challenge,
            device,
            peer.binding,
            signing,
            SourceConsent(),
            0,
        )
    }
}

private fun <T> PairingResult<T>.value(): T = (this as PairingResult.Success).value

private const val CALL_FIXTURE_ID = "31100000-0000-4000-8000-000000000001"

private fun emit(
    field: String,
    value: Int,
) {
    val info = Bundle().apply { putInt(field, value) }
    InstrumentationRegistry.getInstrumentation().sendStatus(2, info)
}
