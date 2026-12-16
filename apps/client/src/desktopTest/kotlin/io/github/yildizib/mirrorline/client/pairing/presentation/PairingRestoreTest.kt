package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkReading
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

// B2: a saved link after restart is read with observe(). A refusal opens the link with forget;
// an offline or unverifiable link is never offered forget.
class PairingRestoreTest {
    @Test
    fun refusedSavedLinkAfterRestartOpensTheLinkWithForgetAvailable() {
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Rejected } }
        val connections = restoreConnections(progress, accepts = true)

        val model = PairingViewModel(connections, null)
        val reading = awaitSourceValue({ model.sourceReading }) { it != null }
        val link = model.sourceLink

        assertEquals(SourceLinkReading.ServerRefused, reading)
        assertNotNull(link, "a saved link must not fall back to the pairing entry")
        assertTrue(model.state.value.linked)
        val consent = SourceConsentViewModel(connections, link, reading)
        assertTrue(consent.state.value.refusedByServer)
        assertFalse(consent.state.value.verified)
    }

    @Test
    fun offlineSavedLinkAfterRestartNeverOffersForget() {
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Unavailable } }
        val connections = restoreConnections(progress, accepts = true)

        val model = PairingViewModel(connections, null)
        val reading = awaitSourceValue({ model.sourceReading }) { it != null }
        val consent = SourceConsentViewModel(connections, assertNotNull(model.sourceLink), reading)

        assertEquals(SourceLinkReading.Unavailable, reading)
        assertFalse(consent.state.value.refusedByServer)
    }

    private fun restoreConnections(
        progress: SourceLinkProgressGateway,
        accepts: Boolean,
    ) = sourceLinkConnections(
        SourceLinkScriptedGateway(),
        { false },
        SourceLinkRecordingAuthority(),
        progress,
        SourceLinkFixedKeys(accepts),
    )
}
