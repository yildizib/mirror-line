package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

// Sharing changes: the server's answer to a save decides what the screen keeps.
class SourceConsentSaveTest {
    @Test
    fun anAcceptedChangeBecomesTheSavedPermissions() {
        val progress = SourceLinkProgressGateway().apply { consentReply = { PairingResult.Success(Unit) } }
        val model = consentModelWithLiveLink(progress)

        model.toggle(SharingPermission.ViewSms)
        model.save()
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }

        assertTrue(SharingPermission.ViewSms in settled.saved.permissions)
        assertEquals(settled.draft, settled.saved.permissions)
        assertNull(settled.error)
        assertFalse(settled.retryRequired)
    }

    @Test
    fun aRejectedChangeKeepsTheSavedPermissionsAndSaysSo() {
        val progress = SourceLinkProgressGateway().apply { consentReply = { PairingResult.Rejected } }
        val model = consentModelWithLiveLink(progress)
        val savedBefore = model.state.value.saved

        model.toggle(SharingPermission.ViewSms)
        model.save()
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }

        assertEquals(savedBefore, settled.saved)
        assertEquals("Could not verify the permission change.", settled.error)
        assertFalse(settled.retryRequired)
    }

    @Test
    fun anUnavailableChangeAsksForARetry() {
        val progress = SourceLinkProgressGateway().apply { consentReply = { PairingResult.Unavailable } }
        val model = consentModelWithLiveLink(progress)

        model.toggle(SharingPermission.ViewSms)
        model.save()
        val settled = awaitSourceValue({ model.state.value }) { !it.saving }

        assertTrue(settled.retryRequired)
        assertEquals("Could not save permissions. Retry this change.", settled.error)
    }

    private fun consentModelWithLiveLink(progress: SourceLinkProgressGateway): SourceConsentViewModel =
        SourceConsentViewModel(
            sourceLinkConnections(
                links = SourceLinkScriptedGateway(),
                progress = progress,
                keys = SourceLinkFixedKeys(accepts = true),
            ),
            sourceLinkSnapshot(),
        )
}
