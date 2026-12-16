package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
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
    fun aRefusedLinkDoesNotShowTheDisconnectFailure() {
        val model = sourceRefusedConsentModel(SourceLinkScriptedGateway(), SourceLinkRecordingAuthority())

        assertFalse(model.state.value.disconnectFailed, "the refusal text explains the link, not a failed disconnect")
    }
}
