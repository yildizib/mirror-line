package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableStateFlow
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.time.Clock
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

// A response that arrives after the phone's clock moved (onResume during a pending request) must not
// bring back rows derived before the move.
class PrimarySourceLinksPendingResumeTest {
    private val validUntil = Instant.parse("2026-12-16T12:00:00Z")

    @Test
    fun failedRefreshKeepsTheRowsDerivedAtResumeNotAtRequestStart() {
        val clock = PendingClock(validUntil.minus(1.seconds))
        val gateway = SourceLinkScriptedGateway()
        gateway.listReply = { PairingResult.Success(listOf(expiringLink())) }
        val model = viewModelFor(gateway, clock)
        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.pending && it.rows.size == 1 }

        val gate = CompletableDeferred<Unit>()
        gateway.listReply = {
            gate.await()
            PairingResult.Unavailable
        }
        model.refresh()
        awaitSourceValue({ model.state.value }) { it.pending }
        clock.instant = validUntil.plus(1.seconds)
        model.onResume()
        awaitExpiredPending(model)

        gate.complete(Unit)
        val settled = awaitSourceValue({ model.state.value }) { !it.pending && it.error != null }

        assertEquals(
            SourceLinkDisplay.Expired,
            settled.rows.single().display,
            "the expired row is not restored as active",
        )
    }

    @Test
    fun refusedChangeAfterResumeKeepsTheRowsDerivedAtResume() {
        val clock = PendingClock(validUntil.minus(1.seconds))
        val gateway = SourceLinkScriptedGateway()
        gateway.listReply = { PairingResult.Success(listOf(expiringLink())) }
        gateway.changeReply = PairingResult.Rejected
        val model = viewModelFor(gateway, clock)
        model.refresh()
        awaitSourceValue({ model.state.value }) { !it.pending && it.rows.size == 1 }

        val gate = CompletableDeferred<Unit>()
        gateway.changeGate = gate
        model.change(expiringLink(), LinkStatus.Suspended)
        awaitSourceValue({ model.state.value }) { it.pending }
        clock.instant = validUntil.plus(1.seconds)
        model.onResume()
        awaitExpiredPending(model)

        gate.complete(Unit)
        val settled = awaitSourceValue({ model.state.value }) { !it.pending && it.error != null }

        assertEquals(SourceLinkDisplay.Expired, settled.rows.single().display)
    }

    private fun viewModelFor(
        gateway: SourceLinkScriptedGateway,
        clock: Clock,
    ) = PrimarySourceLinksViewModel(gateway, SourceLinkFixedKeys(), { "token" }, MutableStateFlow(1L), clock)

    private fun awaitExpiredPending(model: PrimarySourceLinksViewModel) {
        awaitSourceValue({ model.state.value }) {
            it.pending && it.rows.singleOrNull()?.display == SourceLinkDisplay.Expired
        }
    }

    private fun expiringLink() =
        SourceLink(
            challengeId = "challenge-1",
            sourceDeviceId = "source-device-1",
            linkRevision = 1,
            status = LinkStatus.Active,
            lifecycleRevision = 7,
            validUntil = validUntil,
        )

    private class PendingClock(
        var instant: Instant,
    ) : Clock {
        override fun now(): Instant = instant
    }
}
