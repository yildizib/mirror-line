package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

// "Forget this link" is offered only after the server refused the link (a refused progress read),
// is never automatic, and removes only this link's local record. Disconnect sends the server a
// removal of this Source link; the device keys are kept on every path.
class SourceConsentForgetTest {
    @Test
    fun forgetIsNotOfferedBeforeTheServerRefusesTheLink() {
        val gateway = SourceLinkScriptedGateway()
        val authority = SourceLinkRecordingAuthority()
        val model = sourceConsentModel(gateway, authority)

        assertFalse(model.state.value.refusedByServer)
        model.forget()
        assertEquals(0, authority.clearCalls.get(), "forget without a refusal does nothing")
        assertEquals(0, gateway.removalCalls.get())
    }

    @Test
    fun offlineOrServerErrorNeverOffersForget() {
        // The transport maps every answer other than a 400 refusal (offline, 429, 5xx) to Unavailable.
        val authority = SourceLinkRecordingAuthority()
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Unavailable } }
        val model = sourceConsentModel(SourceLinkScriptedGateway(), authority, progress, accepts = true)

        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertFalse(model.state.value.refusedByServer)
        model.forget()
        assertEquals(0, authority.clearCalls.get())
    }

    @Test
    fun serverRefusalOffersForgetAndClearsNothingByItself() {
        val gateway = SourceLinkScriptedGateway()
        val authority = SourceLinkRecordingAuthority()
        val model = sourceRefusedConsentModel(gateway, authority)

        assertTrue(model.state.value.refusedByServer)
        assertFalse(model.state.value.verified)
        assertNotNull(model.state.value.error)
        assertEquals(0, authority.clearCalls.get(), "a refusal must not clear anything")
        assertNotNull(authority.current)
    }

    @Test
    fun rejectedRemovalWithLiveProgressNeverOffersForget() {
        // A rejected removal (for example a stale lifecycle revision) is decided by a fresh read.
        val gateway = SourceLinkScriptedGateway()
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Unavailable } }
        val model = sourceConsentModel(gateway, progress = progress, accepts = true)
        gateway.removalReply = PairingResult.Rejected

        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertEquals(1, gateway.removalCalls.get())
        assertFalse(model.state.value.refusedByServer, "a rejected removal alone must not offer forget")
    }

    @Test
    fun unavailableDisconnectAfterARefusalHidesForgetAgain() {
        val gateway = SourceLinkScriptedGateway()
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Rejected } }
        val model = sourceRefusedConsentModel(gateway, SourceLinkRecordingAuthority(), progress)

        progress.progressReply = { PairingResult.Unavailable }
        gateway.removalReply = PairingResult.Unavailable
        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertFalse(model.state.value.refusedByServer, "an unknown answer must not offer forget")
    }

    @Test
    fun unverifiedLinkNeverOffersForget() {
        val gateway = SourceLinkScriptedGateway()
        val model = sourceConsentModel(gateway)

        // The fixed keys and the unsigned approval fixture fail local verification before any server call.
        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertFalse(model.state.value.refusedByServer)
        assertFalse(model.state.value.verified)
    }

    @Test
    fun confirmedForgetClearsOnlyThisLinkAndMarksItForgotten() {
        val gateway = SourceLinkScriptedGateway()
        val authority = SourceLinkRecordingAuthority()
        val model = sourceRefusedConsentModel(gateway, authority)

        model.forget()

        awaitSourceValue({ model.state.value }) { it.forgotten && !it.saving }
        assertEquals(1, authority.clearCalls.get())
        assertNull(authority.current)
        assertFalse(model.state.value.refusedByServer)
        assertEquals(1, gateway.removalCalls.get(), "forget is local and sends nothing to the server")
    }

    @Test
    fun failedForgetKeepsTheLinkAndCanBeRepeated() {
        val gateway = SourceLinkScriptedGateway()
        val authority = SourceLinkRecordingAuthority()
        val model = sourceRefusedConsentModel(gateway, authority)
        authority.clearFailures = 1

        model.forget()
        awaitSourceValue({ model.state.value }) { it.forgetFailed && !it.saving }
        assertFalse(model.state.value.forgotten)
        assertNotNull(authority.current, "a failed forget must keep the link present for retry")

        model.forget()
        awaitSourceValue({ model.state.value }) { it.forgotten && !it.saving }
        assertEquals(2, authority.clearCalls.get())
        assertNull(authority.current)
    }

    @Test
    fun disconnectSendsTheRemovalWithoutAnyPhoneSessionCheck() {
        val gateway = SourceLinkScriptedGateway()
        gateway.removalReply = PairingResult.Success(Unit)
        val model = sourceConsentModel(gateway)

        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertEquals(1, gateway.removalCalls.get())
    }
}
