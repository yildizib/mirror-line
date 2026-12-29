package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import kotlinx.coroutines.flow.MutableStateFlow
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

// A link change that the phone's screen lock did not confirm must say so; the dialog closing is not a result.
class PrimarySourceLinksConfirmationTest {
    @Test
    fun anUnconfirmedChangeIsReportedAndKeepsTheRows() {
        val model = loadedModel()

        model.confirmationDeclined()

        val state = awaitSourceValue({ model.state.value }) { it.confirmationDeclined }
        assertTrue(state.confirmationDeclined, "the user sees that nothing was changed")
        assertEquals(1, state.rows.size)
        assertFalse(state.pending)
        assertNull(state.error)
    }

    @Test
    fun theNextRequestClearsTheUnconfirmedNotice() {
        val model = loadedModel()
        model.confirmationDeclined()

        model.refresh()
        val settled = awaitSourceValue({ model.state.value }) { !it.pending && !it.confirmationDeclined }

        assertFalse(settled.confirmationDeclined)
    }

    private fun loadedModel(): PrimarySourceLinksViewModel {
        val gateway = SourceLinkScriptedGateway()
        gateway.listReply = { PairingResult.Success(listOf(sourceLinkRow("challenge-1"))) }
        val model = PrimarySourceLinksViewModel(gateway, SourceLinkFixedKeys(), { "token" }, MutableStateFlow(1L))
        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.pending && it.rows.size == 1 }
        return model
    }
}
