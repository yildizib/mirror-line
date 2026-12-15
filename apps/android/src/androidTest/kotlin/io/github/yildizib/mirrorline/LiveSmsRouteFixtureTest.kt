package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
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
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import kotlin.time.Clock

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

                "idle", "serve" -> {
                    fixture.source(checkNotNull(args.getString("operationId")), idle = stage == "idle")
                }

                "offline", "recover" -> {
                    val operationId = checkNotNull(args.getString("operationId"))
                    fixture.primary(operationId, offline = stage == "offline")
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
            if (idle) assertFalse(received) else assertTrue(received)
            assertEquals(SmsActionStatus.Unknown, store.status(operation))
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
