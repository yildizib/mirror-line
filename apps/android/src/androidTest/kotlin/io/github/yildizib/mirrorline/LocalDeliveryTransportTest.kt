package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransferContext
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.ConnectException
import java.net.SocketTimeoutException
import kotlin.time.Instant

class LocalDeliveryTransportTest {
    private fun keys(api: FakeLocalApi): LocalDeliveryKeys {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val pairingKeys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(pairingKeys)
        return LocalDeliveryKeys(AndroidRecipientKeys(context, pairingKeys, crypto), api.open)
    }

    private fun peer(reply: FakeReply): Pair<PairingResult<*>, FakeLocalApi> {
        val api = FakeLocalApi(reply)
        return runBlocking { keys(api).peer("synthetic-credential", CHALLENGE, asSource = true) } to api
    }

    @Test
    fun peerUsesTheInjectedOpenerAndParsesTheBinding() {
        val body =
            """{"binding":{"device":{"accountId":"a","deviceId":"d","generation":2,"signingKeyId":"k"},""" +
                """"publicKey":"p"},"signature":"s"}"""
        val (result, api) = peer(FakeReply(200, body))
        assertEquals(listOf("/delivery/recipient-key/peer?sourceChallenge=$CHALLENGE&asSource=true"), api.paths)
        assertTrue(result is PairingResult.Success)
        assertEquals("Bearer synthetic-credential", api.connections.single().requestHeaders["Authorization"])
    }

    @Test
    fun peerMapsStatusesAndFailures() {
        assertEquals(PairingResult.Rejected, peer(FakeReply(403)).first)
        assertEquals(PairingResult.Rejected, peer(FakeReply(200, "not json")).first)
        assertEquals(PairingResult.Unavailable, peer(FakeReply(401)).first)
        assertEquals(PairingResult.Unavailable, peer(FakeReply(409)).first)
        assertEquals(PairingResult.Unavailable, peer(FakeReply(failure = SocketTimeoutException("t"))).first)
        assertEquals(PairingResult.Unavailable, peer(FakeReply(failure = ConnectException("r"))).first)
    }

    @Test
    fun registerReadsTheRecipientPathThroughTheInjectedOpener() {
        val api = FakeLocalApi(FakeReply(403))
        val result = runBlocking { keys(api).register("synthetic-credential", CHALLENGE) }
        assertEquals(PairingResult.Rejected, result)
        assertEquals(listOf("/delivery/recipient-key?sourceChallenge=$CHALLENGE"), api.paths)
    }

    private val link =
        VerifiedDeliveryLink(
            "synthetic-credential",
            CHALLENGE,
            DeliveryDevice("a", "d", 1, "k"),
            RecipientKeyBinding(DeliveryDevice("a", "p", 1, "k2"), "pk"),
            "peer-signing-key",
            SourceConsent(),
            1,
        )

    @Test
    fun queueUsesTheInjectedOpenerAndMapsStatuses() {
        val ack = FakeLocalApi(FakeReply(204))
        assertEquals(PairingResult.Success(Unit), runBlocking { LocalDeliveryQueue(ack.open).acknowledge(link, "m1") })
        assertEquals(listOf("/delivery/queue/$CHALLENGE/m1/ack"), ack.paths)
        val enqueue = FakeLocalApi(FakeReply(202))
        val queued = runBlocking { LocalDeliveryQueue(enqueue.open).enqueue(link, JSONObject()) }
        assertEquals(PairingResult.Success(Unit), queued)
        val forbidden = FakeLocalApi(FakeReply(403))
        assertEquals(PairingResult.Rejected, runBlocking { LocalDeliveryQueue(forbidden.open).fetch(link) })
        val malformed = FakeLocalApi(FakeReply(200, "not json"))
        assertEquals(PairingResult.Rejected, runBlocking { LocalDeliveryQueue(malformed.open).fetch(link) })
        val refused = FakeLocalApi(FakeReply(failure = ConnectException("r")))
        assertEquals(PairingResult.Unavailable, runBlocking { LocalDeliveryQueue(refused.open).fetch(link) })
    }

    @Test
    fun liveReceiveUsesTheInjectedOpenerAndMapsStatuses() {
        fun receive(reply: FakeReply): Pair<LiveSmsReceive, FakeLocalApi> {
            val api = FakeLocalApi(reply)
            return runBlocking { LocalLiveSmsHttp(open = api.open).receive(link) } to api
        }
        val (idle, api) = receive(FakeReply(204))
        assertEquals(LiveSmsReceive.Idle, idle)
        assertEquals(listOf("/delivery/sms-live/$CHALLENGE/receive"), api.paths)
        assertEquals(LiveSmsReceive.Unavailable, receive(FakeReply(200, "not json")).first)
        assertEquals(LiveSmsReceive.Unavailable, receive(FakeReply(401)).first)
        assertEquals(LiveSmsReceive.Unavailable, receive(FakeReply(failure = SocketTimeoutException("t"))).first)
    }

    private val incoming = IncomingPrimary(REQUEST, REQUEST, "new-key", Instant.parse("2030-01-01T00:00:00Z"))
    private val context = PrimaryTransferContext("a", "d", "old-key", 4, mapOf("c" to "t"))
    private val transfer = SignedPrimaryTransfer(PrimaryTransfer(incoming, context), "approval")

    private fun transferApi(api: FakeLocalApi) = LocalPrimaryTransferApi("installation-1", api.open)

    @Test
    fun primaryTransferContextUsesTheInjectedOpener() {
        val body =
            """{"accountId":"a","deviceId":"d","previousKey":"old","sequence":4,"frozenTransitions":{"c":"t"}}"""
        val ok = FakeLocalApi(FakeReply(200, body))
        val result = runBlocking { transferApi(ok).context("synthetic-access", "new-key") }
        assertEquals(PairingResult.Success(PrimaryTransferContext("a", "d", "old", 4, mapOf("c" to "t"))), result)
        assertEquals(listOf("/primary-transfer/context"), ok.paths)
        val malformed = FakeLocalApi(FakeReply(200, "not json"))
        assertEquals(PairingResult.Rejected, runBlocking { transferApi(malformed).context("t", "k") })
        val bad = FakeLocalApi(FakeReply(400))
        assertEquals(PairingResult.Rejected, runBlocking { transferApi(bad).context("t", "k") })
        val conflict = FakeLocalApi(FakeReply(409))
        assertEquals(PairingResult.Unavailable, runBlocking { transferApi(conflict).context("t", "k") })
        val timeout = FakeLocalApi(FakeReply(failure = SocketTimeoutException("t")))
        assertEquals(PairingResult.Unavailable, runBlocking { transferApi(timeout).context("t", "k") })
    }

    @Test
    fun primaryTransferApproveUsesTheInjectedOpenerAndMapsStatuses() {
        val ok = FakeLocalApi(FakeReply(204))
        assertEquals(PairingResult.Success(Unit), runBlocking { transferApi(ok).approve("t", transfer, "possession") })
        assertEquals(listOf("/primary-transfer/approve"), ok.paths)
        val bad = FakeLocalApi(FakeReply(400))
        assertEquals(PairingResult.Rejected, runBlocking { transferApi(bad).approve("t", transfer, "p") })
        val refused = FakeLocalApi(FakeReply(failure = ConnectException("r")))
        assertEquals(PairingResult.Unavailable, runBlocking { transferApi(refused).approve("t", transfer, "p") })
    }

    private companion object {
        const val CHALLENGE = "5f0d3c1e-8a41-4a53-9a61-0b2d6a1c7e11"
        const val REQUEST = "7a1d3c1e-8a41-4a53-9a61-0b2d6a1c7e22"
    }
}
