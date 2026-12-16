package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.CompletableDeferred
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// A disconnect that leaves a live link connected says so; a refusal explains the link instead.
class SourceConsentDisconnectFailureTest {
    @Test
    fun aRejectedRemovalOfALiveLinkShowsTheDisconnectFailure() {
        val gateway = SourceLinkScriptedGateway().apply { removalReply = PairingResult.Rejected }
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Unavailable } }
        val model = sourceConsentModel(gateway, progress = progress)

        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertTrue(model.state.value.disconnectFailed, "a live link that stayed connected reports the failure")
        assertFalse(model.state.value.refusedByServer)
    }

    @Test
    fun anUnavailableRemovalOfALiveLinkShowsTheDisconnectFailure() {
        val gateway = SourceLinkScriptedGateway().apply { removalReply = PairingResult.Unavailable }
        val progress =
            SourceLinkProgressGateway().apply { progressReply = { PairingResult.Success(liveSourceProgress()) } }
        val model = sourceConsentModel(gateway, progress = progress, accepts = true)

        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertEquals(LinkStatus.Active, model.state.value.status)
        assertTrue(model.state.value.disconnectFailed)
    }

    @Test
    fun aRefreshClearsTheDisconnectFailureWhileItRuns() {
        val gate = CompletableDeferred<Unit>()
        val gateway = SourceLinkScriptedGateway().apply { removalReply = PairingResult.Unavailable }
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Unavailable } }
        val model = sourceConsentModel(gateway, progress = progress, accepts = true)
        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving && it.disconnectFailed }

        progress.progressReply = {
            gate.await()
            PairingResult.Rejected
        }
        model.refresh()
        awaitSourceValue({ model.state.value }) { it.saving }
        assertFalse(model.state.value.disconnectFailed, "the failure is cleared when the next check starts")

        gate.complete(Unit)
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }
        assertTrue(settled.refusedByServer)
        assertFalse(settled.disconnectFailed, "a refusal message never sits beside the old disconnect failure")
    }

    @Test
    fun aRefusedLinkDoesNotShowTheDisconnectFailure() {
        val model = sourceRefusedConsentModel(SourceLinkScriptedGateway(), SourceLinkRecordingAuthority())

        assertFalse(model.state.value.disconnectFailed, "the refusal text explains the link, not a failed disconnect")
    }
}
