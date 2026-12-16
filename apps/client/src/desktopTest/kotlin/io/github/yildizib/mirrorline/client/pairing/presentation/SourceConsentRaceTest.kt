package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import kotlinx.coroutines.CompletableDeferred
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// B1: a late answer must change only the fields its request owns. A session check that completes
// while a refresh is suspended must keep Disconnect enabled once the refresh settles.
class SourceConsentRaceTest {
    @Test
    fun sessionCheckCompletingDuringRefreshKeepsDisconnectEnabled() {
        val presenceGate = CompletableDeferred<Unit>()
        val progressGate = CompletableDeferred<Unit>()
        val presenceCalls = AtomicInteger()
        val presence: suspend () -> Boolean = {
            if (presenceCalls.incrementAndGet() == 1) presenceGate.await()
            false
        }
        val progress =
            SourceLinkProgressGateway().apply {
                progressReply = {
                    progressGate.await()
                    PairingResult.Rejected
                }
            }
        val model =
            SourceConsentViewModel(
                sourceLinkConnections(SourceLinkScriptedGateway(), presence, progress = progress, keys = SourceLinkFixedKeys(accepts = true)),
                sourceLinkSnapshot(),
            )

        model.refresh()
        awaitSourceValue({ model.state.value }) { it.saving }

        presenceGate.complete(Unit)
        awaitSourceValue({ model.state.value }) { !it.mainSessionOnDevice }
        assertTrue(model.state.value.saving, "the refresh is still suspended while the session check completes")

        progressGate.complete(Unit)
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }

        assertFalse(settled.mainSessionOnDevice, "a late refresh must not write back the session value it started with")
        assertTrue(settled.refusedByServer)
    }
}
