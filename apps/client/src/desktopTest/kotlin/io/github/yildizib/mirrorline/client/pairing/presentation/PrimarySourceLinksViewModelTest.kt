package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.time.Clock
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

// The ViewModel launches on the desktop Swing dispatcher, so the tests wait for the first load.
class PrimarySourceLinksViewModelTest {
    private val validUntil = Instant.parse("2026-12-16T12:00:00Z")

    @Test
    fun linkLoadedBeforeItsValidityIsActive() {
        val clock = MovableClock(validUntil.minus(1.seconds))
        val model = viewModelWith(clock, activeLink())

        model.refresh()

        assertEquals(SourceLinkDisplay.Active, awaitRows(model).single().display)
    }

    @Test
    fun linkLoadedAfterItsValidityIsExpired() {
        val clock = MovableClock(validUntil.plus(1.seconds))
        val model = viewModelWith(clock, activeLink())

        model.refresh()

        assertEquals(SourceLinkDisplay.Expired, awaitRows(model).single().display)
    }

    @Test
    fun resumeDerivesExpiryAgainWhenTheClockHasPassedValidity() {
        val clock = MovableClock(validUntil.minus(1.seconds))
        val model = viewModelWith(clock, activeLink())
        model.refresh()
        assertEquals(SourceLinkDisplay.Active, awaitRows(model).single().display)

        clock.instant = validUntil
        model.onResume()

        val rows = model.state.value.rows
        assertEquals(SourceLinkDisplay.Expired, rows.single().display)
        assertEquals(listOf(activeLink()), model.state.value.links)
    }

    private fun activeLink() =
        SourceLink(
            challengeId = "challenge-1",
            sourceDeviceId = "source-device-1",
            linkRevision = 1,
            status = LinkStatus.Active,
            lifecycleRevision = 7,
            validUntil = validUntil,
        )

    private fun viewModelWith(
        clock: Clock,
        vararg links: SourceLink,
    ) = PrimarySourceLinksViewModel(
        linkGateway = FixedLinks(links.toList()),
        deviceKeys = UnusedKeys,
        accessToken = { "access-token" },
        clock = clock,
    )

    private fun awaitRows(model: PrimarySourceLinksViewModel): List<PrimarySourceLinkRow> =
        runBlocking {
            withTimeout(5.seconds) {
                val loaded = model.state.first { it.rows.isNotEmpty() }
                loaded.rows
            }
        }
}

private class MovableClock(
    var instant: Instant,
) : Clock {
    override fun now(): Instant = instant
}

private class FixedLinks(
    private val links: List<SourceLink>,
) : LinkLifecycleGateway {
    override suspend fun list(accessToken: String): PairingResult<List<SourceLink>> = PairingResult.Success(links)

    override suspend fun changeAsPrimary(
        accessToken: String,
        link: SourceLink,
        change: SignedLinkTransition,
    ): PairingResult<Unit> = error("Not used by the expiry tests")

    override suspend fun removeAsSource(
        offer: SourcePairingOffer,
        change: SignedLinkTransition,
    ): PairingResult<Unit> = error("Not used by the expiry tests")
}

private object UnusedKeys : PairingDeviceKeys {
    override suspend fun publicKey(): String = error("Not used by the expiry tests")

    override suspend fun sign(bytes: ByteArray): String = error("Not used by the expiry tests")

    override fun fingerprint(publicKey: String): String? = error("Not used by the expiry tests")

    override fun verify(
        publicKey: String,
        bytes: ByteArray,
        signature: String,
    ): Boolean = error("Not used by the expiry tests")

    override fun digest(bytes: ByteArray): ByteArray = error("Not used by the expiry tests")
}
