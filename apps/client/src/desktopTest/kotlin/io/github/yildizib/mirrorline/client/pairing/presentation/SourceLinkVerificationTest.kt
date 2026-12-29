package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingProgress
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkReading
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.time.Clock
import kotlin.time.Instant

// Branches of one link check: a live answer, a read result, and the cases where the server's answer
// must not verify the saved link.
class SourceLinkVerificationTest {
    private val keys = SourceLinkFixedKeys(accepts = true)
    private val authority = SourceLinkRecordingAuthority()

    @Test
    fun aLiveAnswerObservesTheSavedLink() {
        val progress = answering(PairingResult.Success(liveSourceProgress()))

        val reading = runBlocking { verification(progress).observe(sourceLinkFixture()) }

        assertIs<SourceLinkReading.Observed>(reading)
    }

    @Test
    fun readReturnsTheSnapshotForALiveAnswerAndAFailureForEachRefusal() {
        runBlocking {
            assertIs<PairingResult.Success<SourceLinkSnapshot>>(
                verification(answering(PairingResult.Success(liveSourceProgress()))).read(sourceLinkFixture()),
            )
            assertEquals(
                PairingResult.Rejected,
                verification(answering(PairingResult.Rejected)).read(sourceLinkFixture()),
            )
            assertEquals(
                PairingResult.Unavailable,
                verification(answering(PairingResult.Unavailable)).read(sourceLinkFixture()),
            )
        }
    }

    @Test
    fun aTransferSequenceThatWentBackwardsIsNotVerified() {
        val saved = sourceLinkFixture().copy(transferSequence = 5)

        val reading =
            runBlocking { verification(answering(PairingResult.Success(liveSourceProgress()))).observe(saved) }

        assertEquals(SourceLinkReading.NotVerified, reading)
    }

    @Test
    fun aServerAnswerWithoutTheSavedExchangeIsNotVerified() {
        val saved = sourceLinkFixture()
        val withoutExchange = PairingProgress(null, saved.approval, null, null, emptyList())

        val reading = runBlocking { verification(answering(PairingResult.Success(withoutExchange))).observe(saved) }

        assertEquals(SourceLinkReading.NotVerified, reading)
    }

    @Test
    fun anExpiredApprovalIsNotVerifiedEvenWhenTheServerAgrees() {
        val expired =
            PairingApproval(1, Instant.parse("2000-01-01T00:00:00Z"), "confirmation-fixture", "authorization-fixture")
        val saved = sourceLinkFixture().copy(approval = expired)
        val answer = PairingProgress(saved.exchange, saved.approval, null, null, emptyList())

        val reading = runBlocking { verification(answering(PairingResult.Success(answer))).observe(saved) }

        assertEquals(SourceLinkReading.NotVerified, reading)
    }

    @Test
    fun aLinkSavedBeforeTheComparisonIsNotVerifiedWhileLive() {
        val saved = legacyLink()

        val reading =
            runBlocking { verification(answering(PairingResult.Success(liveSourceProgress()))).observe(saved) }

        assertEquals(SourceLinkReading.NotVerified, reading)
        assertEquals(0, authority.clearCalls.get(), "a stored link is never deleted silently")
    }

    @Test
    fun aLinkSavedBeforeTheComparisonCanStillBeRemovedOnTheSource() {
        val saved = legacyLink()
        val removed = SignedLinkTransition(LinkTransition(LinkStatus.Removed, 1, DeviceRole.Source), "signature")
        val answer = PairingProgress(null, saved.approval, null, removed, emptyList())

        val reading = runBlocking { verification(answering(PairingResult.Success(answer))).observe(saved) }

        assertEquals(LinkStatus.Removed, assertIs<SourceLinkReading.Observed>(reading).snapshot.transition.status)
        assertEquals(1, authority.clearCalls.get())
    }

    private fun legacyLink(): LinkedSource {
        val saved = sourceLinkFixture()
        val old = saved.exchange
        val exchange =
            PairingExchange(
                old.transcript,
                old.sourcePublicKey,
                old.primaryPublicKey,
                old.revision,
                null,
                old.sourceDevice,
            )
        return saved.copy(exchange = exchange)
    }

    private fun answering(result: PairingResult<PairingProgress>): SourceLinkProgressGateway =
        SourceLinkProgressGateway().apply { progressReply = { result } }

    private fun verification(progress: SourceLinkProgressGateway): SourceLinkVerification =
        SourceLinkVerification(progress, keys, authority, PairingTrust(keys, Clock.System::now))
}
