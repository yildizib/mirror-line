package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.SmsSlotConsent
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

private const val FIXTURE_BODY = "Phase 5 fixture SMS 🙂"

class SmsDeliveryFixtureTest {
    @Test
    fun enqueueSyntheticSmsForVerifiedPrimary() {
        val enabled = InstrumentationRegistry.getArguments().getString("smsQueueFixture")
        assumeTrue("Requires the isolated paired Source fixture.", enabled == "true")
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val keys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(keys)
        val recipientKeys = AndroidRecipientKeys(context, keys, crypto)
        val authority = AndroidPairingAuthorityStore(context, keys, recipientKeys, AndroidDeliveryStore(context))
        runBlocking {
            val saved = checkNotNull(authority.load())
            val trust = PairingTrust(keys, Clock.System::now)
            val verified = SourceLinkVerification(LocalPairingApi(keys), keys, authority, trust)
            val live = verified.read(saved).fixtureValue()
            val transcript = live.link.exchange.transcript
            val route = transcript.offer.challengeId
            val credential = live.link.offer.credential
            val gateway = LocalDeliveryKeys(recipientKeys)
            val local = gateway.register(credential, route).fixtureValue()
            val peer = gateway.peer(credential, route, asSource = true).fixtureValue()
            val signingKey = live.primarySigningKey
            assertEquals(transcript.source.deviceId, local.deviceId)
            assertEquals(transcript.primary.deviceId, peer.binding.device.deviceId)
            assertEquals(local.accountId, peer.binding.device.accountId)
            assertEquals(local.generation, peer.binding.device.generation)
            assertEquals(keys.fingerprint(signingKey), peer.binding.device.signingKeyId)
            assertTrue(keys.verify(signingKey, peer.binding.signedBytes(), peer.signature))
            val link =
                VerifiedDeliveryLink(
                    credential,
                    route,
                    local,
                    peer.binding,
                    signingKey,
                    live.consent,
                    live.transition.revision,
                )
            enqueue(link, keys, crypto)
        }
    }

    private suspend fun enqueue(
        link: VerifiedDeliveryLink,
        keys: AndroidPairingKeys,
        crypto: AndroidDeliveryCrypto,
    ) {
        val sim = SmsSim(0, UUID.randomUUID().toString())
        val consent = SmsSlotConsent(0, setOf(SmsPermission.View))
        assertTrue(consent.permitsSource(SmsPermission.View, sim, sim, link.consent))
        val now = Clock.System.now()
        val event = SmsEvent(SmsEvent.VERSION, sim, "+12025550143", SmsDirection.Incoming, now, FIXTURE_BODY)
        val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(link.peer.publicKey)
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                UUID.randomUUID().toString(),
                link.local.deviceId,
                link.peer.device.deviceId,
                link.local.generation,
                keys.digest(key).toHexString(),
                now + 10.minutes,
                DeliveryPurpose.Event,
                SmsPermission.View.sharingPermission,
            )
        val envelope = crypto.seal(header, key, SmsEventJson.encode(event), now)
        assertTrue(LocalDeliveryQueue().enqueue(link, envelope.toDeliveryJson()) is PairingResult.Success)
    }

    private fun <T> PairingResult<T>.fixtureValue(): T = checkNotNull((this as? PairingResult.Success)?.value)
}
