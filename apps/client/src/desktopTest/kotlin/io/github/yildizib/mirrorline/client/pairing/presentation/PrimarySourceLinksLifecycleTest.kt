package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.flow.MutableStateFlow
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

// The Main's suspend, resume and remove path, and the rows shown after a session ends or changes.
class PrimarySourceLinksLifecycleTest {
    private val generation = MutableStateFlow(1L)

    @Test
    fun suspendSucceedsAndTheListShowsTheSuspendedLink() {
        val gateway =
            answeringTo(
                initial = listOf(sourceLinkRow("link-main", LinkStatus.Active)),
                after = listOf(sourceLinkRow("link-main", LinkStatus.Suspended)),
            )
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        model.change(onlyLink(model), LinkStatus.Suspended)
        val settled = awaitOutcome(model) { it.links.singleOrNull()?.status == LinkStatus.Suspended }

        assertEquals(LinkStatus.Suspended, settled.links.single().status)
        assertNull(settled.error)
        assertEquals(1, gateway.changeCalls.get())
    }

    @Test
    fun resumeSucceedsAndTheListShowsTheActiveLink() {
        val gateway =
            answeringTo(
                initial = listOf(sourceLinkRow("link-main", LinkStatus.Suspended)),
                after = listOf(sourceLinkRow("link-main", LinkStatus.Active)),
            )
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        model.change(onlyLink(model), LinkStatus.Active)
        val settled = awaitOutcome(model) { it.links.singleOrNull()?.status == LinkStatus.Active }

        assertEquals(LinkStatus.Active, settled.links.single().status)
        assertNull(settled.error)
        assertEquals(1, settled.rows.size)
    }

    @Test
    fun removeSucceedsAndTheListNoLongerShowsTheLink() {
        val gateway =
            answeringTo(
                initial = listOf(sourceLinkRow("link-main", LinkStatus.Active)),
                after = emptyList(),
            )
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        model.change(onlyLink(model), LinkStatus.Removed)
        val settled = awaitOutcome(model) { it.links.isEmpty() }

        assertTrue(settled.links.isEmpty())
        assertTrue(settled.rows.isEmpty())
        assertNull(settled.error)
    }

    @Test
    fun refusedSuspendKeepsTheRowsAndSaysSo() {
        val gateway =
            answeringTo(
                initial = listOf(sourceLinkRow("link-main", LinkStatus.Active)),
                after = emptyList(),
            )
        gateway.changeReply = PairingResult.Rejected
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        model.change(onlyLink(model), LinkStatus.Suspended)
        val settled = awaitSourceValue({ model.state.value }) { !it.pending && it.error != null }

        assertEquals(LinkStatus.Active, settled.links.single().status)
        assertEquals(1, settled.rows.size)
        assertEquals(ERROR, settled.error)
    }

    @Test
    fun refusedRemoveKeepsTheRowsAndSaysSo() {
        val gateway =
            answeringTo(
                initial = listOf(sourceLinkRow("link-main", LinkStatus.Active)),
                after = emptyList(),
            )
        gateway.changeReply = PairingResult.Rejected
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        model.change(onlyLink(model), LinkStatus.Removed)
        val settled = awaitSourceValue({ model.state.value }) { !it.pending && it.error != null }

        assertEquals(1, settled.links.size)
        assertEquals(ERROR, settled.error)
    }

    @Test
    fun resumeAfterSignOutShowsNoRowOfTheEndedSession() {
        val gateway =
            answeringTo(
                initial = listOf(sourceLinkRow("link-a", LinkStatus.Active)),
                after = emptyList(),
            )
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        generation.value = 2L
        model.onResume()

        val settled = awaitSourceValue({ model.state.value }) { it.rows.isEmpty() && it.links.isEmpty() }
        assertTrue(settled.rows.isEmpty(), "rows of the ended session never reappear on resume")
        assertTrue(settled.links.isEmpty())
    }

    @Test
    fun resumeAfterAnAccountChangeShowsOnlyTheNewAccountsRows() {
        val gateway = SourceLinkScriptedGateway()
        gateway.listReply = { PairingResult.Success(listOf(sourceLinkRow("link-a", LinkStatus.Active))) }
        val model = modelFor(gateway)
        refreshAndAwait(model, rows = 1)

        generation.value = 2L
        gateway.listReply = { PairingResult.Success(listOf(sourceLinkRow("link-b", LinkStatus.Active))) }
        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.pending && it.rows.size == 1 }
        model.onResume()

        val settled =
            awaitSourceValue({ model.state.value }) { state ->
                state.rows.map { it.link.challengeId } == listOf("link-b")
            }
        val challenges = settled.rows.map { it.link.challengeId }
        assertEquals(listOf("link-b"), challenges, "resume shows the new account's rows only")
    }

    private fun answeringTo(
        initial: List<SourceLink>,
        after: List<SourceLink>,
    ): SourceLinkScriptedGateway {
        val gateway = SourceLinkScriptedGateway()
        gateway.changeReply = PairingResult.Success(Unit)
        gateway.listReply = {
            val rows = if (gateway.changeCalls.get() == 0) initial else after
            PairingResult.Success(rows)
        }
        return gateway
    }

    private fun onlyLink(model: PrimarySourceLinksViewModel): SourceLink {
        val current = model.state.value
        return current.links.single()
    }

    private fun modelFor(gateway: SourceLinkScriptedGateway): PrimarySourceLinksViewModel =
        PrimarySourceLinksViewModel(gateway, SourceLinkFixedKeys(), { "access-token" }, generation)

    private fun refreshAndAwait(
        model: PrimarySourceLinksViewModel,
        rows: Int,
    ) {
        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.pending && it.rows.size == rows }
    }

    private companion object {
        const val ERROR = "Unable to update Source devices."
    }
}

/** The state flow follows the model asynchronously: wait for the outcome, never for !pending alone. */
private fun awaitOutcome(
    model: PrimarySourceLinksViewModel,
    outcome: (PrimaryLinksState) -> Boolean,
) = awaitSourceValue({ model.state.value }) { !it.pending && outcome(it) }
