package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.util.concurrent.atomic.AtomicReference
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

// The Source list belongs to one session generation. Generation changes on sign-in, sign-out and
// session end; a token refresh of the same session keeps it.
class PrimarySourceLinksSessionTest {
    private val accountA = sourceLinkRow("link-a")
    private val accountB = sourceLinkRow("link-b")

    @Test
    fun sameSessionTokenRefreshKeepsTheRowsUntilTheNewListArrives() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference("token-1")
        val generation = MutableStateFlow(1L)
        gateway.listReply = { t ->
            if (t == "token-1") PairingResult.Success(listOf(accountA)) else PairingResult.Unavailable
        }
        val model = model(gateway, token, generation)
        refreshAndAwait(model) { it.links == listOf(accountA) && !it.pending }

        token.set("token-2")
        assertEquals(listOf(accountA), model.state.value.links, "a token change alone must not empty the list")

        refreshAndAwait(model) { it.error != null && !it.pending }
        assertEquals(listOf(accountA), model.state.value.links, "an unavailable refresh keeps the rows")
    }

    @Test
    fun refusedTokenClearsTheRowsOfTheSession() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference<String?>("token-1")
        val generation = MutableStateFlow(1L)
        gateway.listReply = { PairingResult.Success(listOf(accountA)) }
        val model = model(gateway, token, generation)
        refreshAndAwait(model) { it.links == listOf(accountA) && !it.pending }

        gateway.listReply = { PairingResult.Rejected }
        token.set(null)
        refreshAndAwait(model) { it.error != null && !it.pending }

        assertTrue(shownRows(model).isEmpty(), "a refused session shows no rows")
        assertNotNull(model.state.value.error)
    }

    @Test
    fun endedSessionHidesTheRowsBeforeAnyRefresh() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference("token-1")
        val generation = MutableStateFlow(1L)
        gateway.listReply = { PairingResult.Success(listOf(accountA)) }
        val model = model(gateway, token, generation)
        refreshAndAwait(model) { it.links == listOf(accountA) && !it.pending }

        generation.value = 2L

        awaitSourceValue({ model.state.value }) { it.links.isEmpty() && !it.pending && it.error == null }
    }

    @Test
    fun secondAccountNeverSeesTheFirstAccountRowsEvenWhileItsRefreshIsUnavailable() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference("token-a")
        val generation = MutableStateFlow(1L)
        gateway.listReply = { t ->
            if (t == "token-a") PairingResult.Success(listOf(accountA)) else PairingResult.Unavailable
        }
        val model = model(gateway, token, generation)
        refreshAndAwait(model) { it.links == listOf(accountA) && !it.pending }

        generation.value = 2L
        token.set("token-b")
        awaitSourceValue({ model.state.value }) { it.links.isEmpty() }
        refreshAndAwait(model) { it.error != null && !it.pending }

        assertTrue(shownRows(model).isEmpty(), "account B must not see account A rows")
    }

    @Test
    fun lateResponseForAnEndedSessionNeverFillsTheNewSession() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference("token-a")
        val generation = MutableStateFlow(1L)
        val lateAnswer = CompletableDeferred<Unit>()
        gateway.listReply = { t ->
            if (t == "token-a") {
                lateAnswer.await()
                PairingResult.Success(listOf(accountA))
            } else {
                PairingResult.Success(listOf(accountB))
            }
        }
        val model = model(gateway, token, generation)
        model.refresh()
        awaitSourceValue({ model.state.value }) { it.pending }

        generation.value = 2L
        token.set("token-b")
        refreshAndAwait(model) { it.links == listOf(accountB) && !it.pending }
        lateAnswer.complete(Unit)

        awaitSourceValue({ model.state.value }) { !it.pending && it.links == listOf(accountB) }
        Thread.sleep(LATE_WINDOW_MILLIS)
        assertEquals(listOf(accountB), model.state.value.links, "the ended session's answer must be dropped")
    }

    @Test
    fun pendingRefreshOfAnEndedSessionDoesNotBlockTheNewSession() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference("token-a")
        val generation = MutableStateFlow(1L)
        val lateAnswer = CompletableDeferred<Unit>()
        gateway.listReply = { t ->
            if (t == "token-a") {
                lateAnswer.await()
                PairingResult.Success(listOf(accountA))
            } else {
                PairingResult.Success(listOf(accountB))
            }
        }
        val model = model(gateway, token, generation)
        model.refresh()
        awaitSourceValue({ model.state.value }) { it.pending }

        generation.value = 2L
        token.set("token-b")
        model.refresh()

        awaitSourceValue({ model.state.value }) { !it.pending && it.links == listOf(accountB) }
        lateAnswer.complete(Unit)
    }

    @Test
    fun refusedChangeKeepsTheRowsOfTheSession() {
        val gateway = SourceLinkScriptedGateway()
        val token = AtomicReference("token-1")
        val generation = MutableStateFlow(1L)
        gateway.listReply = { PairingResult.Success(listOf(accountA)) }
        val model = model(gateway, token, generation)
        refreshAndAwait(model) { it.links == listOf(accountA) && !it.pending }

        model.change(accountA, LinkStatus.Suspended)

        awaitSourceValue({ model.state.value }) { !it.pending && it.error != null }
        assertEquals(listOf(accountA), model.state.value.links)
        assertEquals(1, gateway.changeCalls.get())
    }

    private fun shownRows(model: PrimarySourceLinksViewModel) = model.state.value.links

    private fun model(
        gateway: SourceLinkScriptedGateway,
        token: AtomicReference<String?>,
        generation: StateFlow<Long>,
    ) = PrimarySourceLinksViewModel(sourceLinkConnections(gateway, { false }), { token.get() }, generation)

    private fun refreshAndAwait(
        model: PrimarySourceLinksViewModel,
        settled: (PrimaryLinksState) -> Boolean,
    ) {
        model.refresh()
        awaitSourceValue({ model.state.value }) { settled(it) }
    }

    private companion object {
        const val LATE_WINDOW_MILLIS = 200L
    }
}
