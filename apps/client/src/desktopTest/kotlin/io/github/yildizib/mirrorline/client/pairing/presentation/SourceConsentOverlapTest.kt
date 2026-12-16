package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlinx.coroutines.CompletableDeferred
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// Guard test: while a refresh of a Source link is running, a second action is refused and changes nothing.
// The refresh is held open by a gate, so the guard is exercised while the request is truly in flight.
class SourceConsentOverlapTest {
    @Test
    fun aDisconnectWhileARefreshIsRunningIsRefusedAndSendsNothing() {
        val gate = CompletableDeferred<Unit>()
        val gateway = SourceLinkScriptedGateway().apply { removalReply = PairingResult.Success(Unit) }
        val model = refreshHeldOpen(gateway, gate)

        val whileRunning = model.state.value
        model.disconnect()

        assertEquals(0, gateway.removalCalls.get(), "no removal is sent while a refresh is running")
        assertEquals(whileRunning, model.state.value, "the refused action changes no state")

        gate.complete(Unit)
        awaitSourceValue({ model.state.value }) { !it.saving }
        assertEquals(0, gateway.removalCalls.get())
    }

    @Test
    fun aSharingChangeWhileARefreshIsRunningIsRefused() {
        val gate = CompletableDeferred<Unit>()
        val model = refreshHeldOpen(SourceLinkScriptedGateway(), gate)
        val draftBefore = model.state.value.draft

        model.toggle(SharingPermission.ViewSms)
        model.save()
        assertEquals(draftBefore, model.state.value.draft, "a change is refused while the refresh is running")
        assertTrue(model.state.value.saving)

        gate.complete(Unit)
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }
        assertEquals(draftBefore, settled.draft)
        assertFalse(settled.verified)
    }

    private fun refreshHeldOpen(
        gateway: SourceLinkScriptedGateway,
        gate: CompletableDeferred<Unit>,
    ): SourceConsentViewModel {
        val progress =
            SourceLinkProgressGateway().apply {
                progressReply = {
                    gate.await()
                    PairingResult.Rejected
                }
            }
        val model =
            SourceConsentViewModel(
                sourceLinkConnections(
                    links = gateway,
                    progress = progress,
                    keys = SourceLinkFixedKeys(accepts = true),
                ),
                sourceLinkSnapshot(),
            )
        model.refresh()
        awaitSourceValue({ model.state.value }) { it.saving }
        return model
    }
}
