package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibilityResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import java.net.ConnectException
import java.net.SocketTimeoutException
import kotlin.time.Instant

class LocalPairingTransportTest {
    private val offer =
        SourcePairingOffer(
            PairingOffer(CHALLENGE, "key-1", Instant.parse("2030-01-01T00:00:00Z")),
            "synthetic-credential",
            null,
        )

    private fun pairing(api: FakeLocalApi) =
        LocalPairingApi(AndroidPairingKeys(InstrumentationRegistry.getInstrumentation().targetContext), api.open)

    private fun confirm(reply: FakeReply): Pair<PairingResult<Unit>, FakeLocalApi> {
        val api = FakeLocalApi(reply)
        return runBlocking { pairing(api).confirmSource(offer, "synthetic-signature") } to api
    }

    @Test
    fun confirmSourceUsesTheInjectedOpener() {
        val (result, api) = confirm(FakeReply(204))
        assertEquals(PairingResult.Success(Unit), result)
        assertEquals(listOf("/pairing/$CHALLENGE/source-confirmation"), api.paths)
        assertEquals("Bearer synthetic-credential", api.connections.single().requestHeaders["Authorization"])
    }

    @Test
    fun pairingStatusesAreMapped() {
        assertEquals(PairingResult.Rejected, confirm(FakeReply(400)).first)
        assertEquals(PairingResult.Unavailable, confirm(FakeReply(401)).first)
        assertEquals(PairingResult.Unavailable, confirm(FakeReply(409)).first)
        assertEquals(PairingResult.Unavailable, confirm(FakeReply(429, headers = mapOf("Retry-After" to "5"))).first)
        assertEquals(PairingResult.Unavailable, confirm(FakeReply(failure = SocketTimeoutException("t"))).first)
        assertEquals(PairingResult.Unavailable, confirm(FakeReply(failure = ConnectException("r"))).first)
    }

    @Test
    fun malformedCreateOfferBodyIsRejectedOrUnavailableButNeverSucceeds() {
        val api = FakeLocalApi(FakeReply(200, "not json"))
        val result = runBlocking { pairing(api).createOffer("synthetic-public-key") }
        assertEquals(listOf("/pairing"), api.paths)
        assertEquals(PairingResult.Rejected, result)
    }

    @Test
    fun sourceEligibilityUsesTheInjectedOpener() {
        val body = """{"sourceLimit":5,"sourceCount":2,"eligible":true}"""
        val api = FakeLocalApi(FakeReply(200, body))
        val result = runBlocking { pairing(api).sourceEligibility("synthetic-access") }
        assertEquals(listOf("/pairing/eligibility"), api.paths)
        assertEquals(true, result is SourceEligibilityResult.Known)
    }

    private fun lifecycle(api: FakeLocalApi): LinkLifecycleGateway = LocalLinkLifecycleApi(api.open)

    private val link = SourceLink(CHALLENGE, "source-1", 1, LinkStatus.Active, 3)
    private val change = SignedLinkTransition(LinkTransition(LinkStatus.Suspended, 4, DeviceRole.Primary), "sig")

    @Test
    fun linkListUsesTheInjectedOpenerAndMapsStatuses() {
        val ok = FakeLocalApi(FakeReply(200, """{"items":[]}"""))
        runBlocking { lifecycle(ok).list("synthetic-access") }
        assertEquals(listOf("/device-links"), ok.paths)
        for ((status, expected) in listOf(400 to PairingResult.Rejected, 401 to PairingResult.Unavailable)) {
            val api = FakeLocalApi(FakeReply(status))
            assertEquals(expected, runBlocking { lifecycle(api).list("t") })
        }
        val timeout = FakeLocalApi(FakeReply(failure = SocketTimeoutException("t")))
        assertEquals(PairingResult.Unavailable, runBlocking { lifecycle(timeout).list("t") })
    }

    @Test
    fun linkChangesUseTheInjectedOpenerAndMapStatuses() {
        val ok = FakeLocalApi(FakeReply(204))
        assertEquals(PairingResult.Success(Unit), runBlocking { lifecycle(ok).changeAsPrimary("t", link, change) })
        assertEquals(listOf("/device-links/$CHALLENGE/primary"), ok.paths)
        val removed = FakeLocalApi(FakeReply(400))
        val result = runBlocking { lifecycle(removed).removeAsSource(offer, change) }
        assertEquals(PairingResult.Rejected, result)
        assertEquals(listOf("/device-links/$CHALLENGE/source"), removed.paths)
        val conflict = FakeLocalApi(FakeReply(409))
        assertEquals(PairingResult.Unavailable, runBlocking { lifecycle(conflict).changeAsPrimary("t", link, change) })
    }

    private companion object {
        const val CHALLENGE = "5f0d3c1e-8a41-4a53-9a61-0b2d6a1c7e11"
    }
}
