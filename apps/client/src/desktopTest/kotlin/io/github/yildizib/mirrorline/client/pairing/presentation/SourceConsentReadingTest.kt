package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import java.io.IOException
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// A check that reads the link from the server: a live answer verifies the screen, and a storage fault
// while reading is treated as unavailable, never as a refusal.
class SourceConsentReadingTest {
    @Test
    fun aLiveAnswerVerifiesTheConsentScreen() {
        val progress =
            SourceLinkProgressGateway().apply { progressReply = { PairingResult.Success(liveSourceProgress()) } }
        val model =
            SourceConsentViewModel(
                sourceLinkConnections(
                    links = SourceLinkScriptedGateway(),
                    progress = progress,
                    keys = SourceLinkFixedKeys(accepts = true),
                ),
                sourceLinkSnapshot(),
            )

        model.refresh()
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }

        assertTrue(settled.verified)
        assertFalse(settled.refusedByServer)
        assertEquals(LinkStatus.Active, settled.status)
        assertEquals(null, settled.error)
    }

    @Test
    fun aStorageFaultWhileReadingIsUnavailableNotARefusal() {
        val progress =
            SourceLinkProgressGateway().apply {
                progressReply = { throw PairingStorageException(IOException("fixture read fault")) }
            }
        val model =
            SourceConsentViewModel(
                sourceLinkConnections(
                    links = SourceLinkScriptedGateway(),
                    progress = progress,
                    keys = SourceLinkFixedKeys(accepts = true),
                ),
                sourceLinkSnapshot(),
            )

        model.refresh()
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }

        assertFalse(settled.verified)
        assertFalse(settled.refusedByServer, "an unavailable reading never offers forget")
    }
}
