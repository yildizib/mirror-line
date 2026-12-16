package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import java.io.IOException
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

// "Forget this link" is offered only after the server refused the link (a refused progress read),
// is never automatic, and removes only this link's local state. A Main session on the phone blocks
// server disconnect.
class SourceConsentForgetTest {
    @Test
    fun forgetIsNotOfferedBeforeTheServerRefusesTheLink() {
        val gateway = SourceLinkScriptedGateway()
        val model = consentModel(gateway)
        awaitReady(model)

        assertFalse(model.state.value.refusedByServer)
        assertEquals(0, gateway.removalCalls.get())
    }

    @Test
    fun serverRefusalOffersForgetAndClearsNothingByItself() {
        val gateway = SourceLinkScriptedGateway()
        val authority = SourceLinkRecordingAuthority()
        val model = refusedModel(gateway, authority)

        assertTrue(model.state.value.refusedByServer)
        assertFalse(model.state.value.verified)
        assertNotNull(model.state.value.error)
        assertEquals(0, authority.clearCalls.get(), "a refusal must not clear anything")
        assertNotNull(authority.current)
        Thread.sleep(SETTLE_MILLIS)
        assertEquals(0, authority.clearCalls.get(), "nothing is forgotten without the user's confirmation")
    }

    @Test
    fun rejectedRemovalWithLiveProgressNeverOffersForget() {
        // B3: a rejected removal (for example a stale lifecycle revision) is decided by a fresh read.
        val gateway = SourceLinkScriptedGateway()
        val progress = SourceLinkProgressGateway().apply { progressReply = { PairingResult.Unavailable } }
        val model = consentModel(gateway, progress = progress, accepts = true)
        awaitReady(model)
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
        val model = refusedModel(gateway, SourceLinkRecordingAuthority(), progress)

        progress.progressReply = { PairingResult.Unavailable }
        gateway.removalReply = PairingResult.Unavailable
        model.disconnect()
        awaitSourceValue({ model.state.value }) { !it.saving }

        assertFalse(model.state.value.refusedByServer, "an unknown answer must not offer forget")
    }

    @Test
    fun unverifiedLinkNeverOffersForget() {
        val gateway = SourceLinkScriptedGateway()
        val model = consentModel(gateway)
        awaitReady(model)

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
        val model = refusedModel(gateway, authority)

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
        val model = refusedModel(gateway, authority)
        authority.clearFailures = 1

        model.forget()
        awaitSourceValue({ model.state.value }) { it.forgetFailed && !it.saving }
        assertFalse(model.state.value.forgotten)
        assertNotNull(authority.current, "a failed forget must keep the link closed but present for retry")

        model.forget()
        awaitSourceValue({ model.state.value }) { it.forgotten && !it.saving }
        assertEquals(2, authority.clearCalls.get())
        assertNull(authority.current)
    }

    @Test
    fun disconnectIsBlockedWhileAMainSessionIsOnThePhone() {
        val gateway = SourceLinkScriptedGateway()
        gateway.removalReply = PairingResult.Success(Unit)
        val model = consentModel(gateway, mainSessionOnPhone = { true })
        awaitSourceValue({ model.state.value }) { it.mainSessionOnDevice }

        model.disconnect()
        Thread.sleep(SETTLE_MILLIS)

        assertEquals(0, gateway.removalCalls.get(), "no server removal while the Main shares the keys")
        assertTrue(model.state.value.mainSessionOnDevice)
    }

    @Test
    fun disconnectStaysClosedUntilTheSessionCheckFinishes() {
        val gateway = SourceLinkScriptedGateway()
        gateway.removalReply = PairingResult.Success(Unit)
        val model =
            consentModel(gateway, mainSessionOnPhone = { throw SessionStorageException(IOException("fixture")) })

        assertTrue(model.state.value.mainSessionOnDevice, "unknown session presence fails closed")
        model.disconnect()
        Thread.sleep(SETTLE_MILLIS)
        assertEquals(0, gateway.removalCalls.get())
    }

    private fun consentModel(
        gateway: SourceLinkScriptedGateway,
        authority: SourceLinkRecordingAuthority = SourceLinkRecordingAuthority(),
        progress: SourceLinkProgressGateway = SourceLinkProgressGateway(),
        accepts: Boolean = false,
        mainSessionOnPhone: suspend () -> Boolean = { false },
    ) = SourceConsentViewModel(
        sourceLinkConnections(
            gateway,
            mainSessionOnPhone,
            authority,
            progress,
            SourceLinkFixedKeys(accepts),
        ),
        sourceLinkSnapshot(),
    )

    /** A link the server refuses: approvals verify, progress answers Rejected, and disconnect is refused too. */
    private fun refusedModel(
        gateway: SourceLinkScriptedGateway,
        authority: SourceLinkRecordingAuthority,
        progress: SourceLinkProgressGateway = SourceLinkProgressGateway().apply {
            progressReply = { PairingResult.Rejected }
        },
    ): SourceConsentViewModel {
        gateway.removalReply = PairingResult.Rejected
        val model = consentModel(gateway, authority, progress, accepts = true)
        awaitReady(model)
        model.disconnect()
        awaitSourceValue({ model.state.value }) { it.refusedByServer && !it.saving }
        return model
    }

    private fun awaitReady(model: SourceConsentViewModel) {
        awaitSourceValue({ model.state.value }) { !it.mainSessionOnDevice }
    }

    private companion object {
        const val SETTLE_MILLIS = 200L
    }
}
