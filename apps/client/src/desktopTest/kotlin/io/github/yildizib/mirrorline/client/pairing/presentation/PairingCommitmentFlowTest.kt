package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingProgress
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceCancellation
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibilityResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkReading
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.runBlocking
import java.security.MessageDigest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Instant

// Two phones and a server that can lie: neither phone shows a code or signs before its own round compared.
@Suppress("TooManyFunctions") // One test per rule of the protocol.
class PairingCommitmentFlowTest {
    private val server = FakeServer()
    private val sourceAuthority = SourceLinkRecordingAuthority(null)
    private val source = PairingViewModel(connections("source", server, 1, sourceAuthority), null)
    private val primary = PairingViewModel(connections("primary", server, 2), { "token" })

    private fun settle(
        model: PairingViewModel,
        act: PairingViewModel.() -> Unit,
    ): PairingUiState {
        // The previous request publishes its state a moment before its job completes; a call before that is ignored.
        Thread.sleep(JOB_END_MILLIS)
        model.act()
        return awaitSourceValue({ model.state.value }) { !it.pending }
    }

    private fun claimed() {
        settle(source) { startSource() }
        settle(primary) { readQr(server.offer) }
    }

    @Test
    fun bothPhonesShowTheSameCodeOnlyAfterTheOrderedReveals() {
        claimed()
        assertNull(settle(source) { refresh() }.comparison, "the Source has not seen the Main nonce")
        assertNull(settle(source) { refresh() }.comparison)
        val primaryCode = settle(primary) { refresh() }.comparison
        assertNotNull(server.primaryNonce, "the Main revealed after the Source nonce arrived")
        val sourceCode = settle(source) { refresh() }.comparison

        assertNotNull(sourceCode)
        assertEquals(sourceCode, primaryCode)
        assertTrue(Regex("""\d{3} - \d{3}""").matches(sourceCode))
        assertEquals(SOURCE_DEVICE, primary.state.value.sourceDevice)
    }

    @Test
    fun theSourceRevealsOnlyWhenTheMainCommittedAndTheMainOnlyAfterTheSource() {
        settle(source) { startSource() }
        settle(source) { refresh() }
        assertNull(server.sourceNonce, "nothing is claimed yet")
        settle(primary) { readQr(server.offer) }
        assertNull(settle(primary) { refresh() }.comparison)
        assertNull(server.primaryNonce, "the Main waits for the Source nonce")
        settle(source) { refresh() }
        assertNotNull(server.sourceNonce)
        assertNull(server.primaryNonce)
        settle(primary) { refresh() }
        assertNotNull(server.primaryNonce)
    }

    @Test
    fun noPhoneConfirmsOrApprovesBeforeItsOwnRoundCompared() {
        claimed()
        settle(source) { confirmSource() }
        assertEquals(0, server.confirmations)
        val approving = settle(primary) { approve() }
        assertEquals(0, server.approvals)
        assertNotNull(approving.error)
        assertFalse(primary.state.value.readyToApprove)
    }

    @Test
    fun aMainNonceThatDoesNotOpenTheCommitmentEndsTheSourceComparison() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        server.primaryNonce = PairingNonce("9".repeat(HEX))

        val state = settle(source) { refresh() }

        assertNull(state.comparison)
        assertNotNull(state.error)
    }

    @Test
    fun aChangedSourceDeviceAfterTheSourceRevealedEndsThePairing() {
        claimed()
        settle(source) { refresh() }
        server.device = SourceDevice("Evil Phone", "14")

        val state = settle(source) { refresh() }

        assertNull(state.comparison)
        assertNotNull(state.error)
        settle(source) { confirmSource() }
        assertEquals(0, server.confirmations)
    }

    @Test
    fun aChangedSourceNonceAfterTheMainRevealedEndsTheMainPairing() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        server.sourceNonce = PairingNonce("8".repeat(HEX))

        val state = settle(primary) { refresh() }

        assertNotNull(state.error)
        assertFalse(state.readyToApprove)
        settle(primary) { approve() }
        assertEquals(0, server.approvals)
    }

    @Test
    fun aSwappedCommitmentIsRefusedByTheMain() {
        claimed()
        server.commitment = "f".repeat(HEX)
        settle(source) { refresh() }

        val state = settle(primary) { refresh() }

        assertNotNull(state.error)
        assertNull(server.primaryNonce)
    }

    @Test
    fun aLostRevealResponseIsRetriedWithTheSameNonce() {
        claimed()
        settle(source) { refresh() }
        server.failNextPrimaryReveal = true
        assertNotNull(settle(primary) { refresh() }.error)
        assertNull(primary.state.value.comparison)

        val retried = settle(primary) { refresh() }

        assertNull(retried.error)
        assertNotNull(retried.comparison)
        assertEquals(1, server.primaryNoncesSent.toSet().size, "one nonce for the whole round")
        assertEquals(2, server.primaryNoncesSent.size)
    }

    @Test
    fun theApprovalAndConfirmationCoverTheComparedNoncesAndDevice() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        settle(source) { refresh() }
        settle(source) { confirmSource() }
        settle(primary) { refresh() }
        assertTrue(primary.state.value.readyToApprove)

        settle(primary) { approve() }

        assertEquals(1, server.confirmations)
        assertEquals(1, server.approvals)
        // The fake keys sign a digest of the bytes, so a signature over other nonces or device would differ.
        assertEquals(server.expectedSignature(PairingPurpose.SourceConfirmation), server.sourceSignedWith)
        assertEquals(server.expectedSignature(PairingPurpose.PrimaryApproval), server.approvalSignedWith)
    }

    @Test
    fun aServerThatChangesTheDeviceTextOnBothPhonesGetsNoCodeNoRevealAndNoSignature() {
        server.device = SourceDevice("Evil Phone", "14")
        claimed()

        val state = settle(source) { refresh() }

        assertNull(state.comparison)
        assertNotNull(state.error)
        assertNull(server.sourceNonce, "the Source never revealed for text it did not offer")
        settle(source) { confirmSource() }
        assertEquals(0, server.confirmations)
        assertNull(sourceAuthority.current)
    }

    @Test
    fun anApprovalWithAnotherPrimaryKeyIsNotSaved() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        settle(source) { refresh() }
        settle(source) { confirmSource() }
        settle(primary) { refresh() }
        settle(primary) { approve() }
        server.primaryKey = "attacker-key"

        val state = settle(source) { refresh() }

        assertNotNull(state.error)
        assertFalse(state.linked)
        assertNull(sourceAuthority.current, "nothing was saved")
    }

    @Test
    fun anEarlierSourceConfirmationDoesNotCountForANewOffer() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        settle(source) { refresh() }
        settle(source) { confirmSource() }
        assertEquals(1, server.confirmations)

        settle(source) { startSource() }
        settle(source) { refresh() }
        val state = settle(source) { refresh() }

        assertFalse(state.sourceConfirmed, "the user has not pressed Codes match for this offer")
    }

    @Test
    fun anAbandonedPairingLeavesNoCodeAndNoButtonOnEitherPhone() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        assertNotNull(settle(source) { refresh() }.comparison)
        server.sourceNonce = PairingNonce("8".repeat(HEX))

        val onPrimary = settle(primary) { refresh() }
        val onSource = settle(source) { refresh() }

        for (state in listOf(onPrimary, onSource)) {
            assertNotNull(state.error)
            assertNull(state.comparison)
            assertNull(state.sourceDevice)
            assertFalse(state.readyToApprove)
            assertFalse(state.sourceConfirmed)
        }
    }

    @Test
    fun aNetworkFailureKeepsTheCodeOnScreen() {
        claimed()
        settle(source) { refresh() }
        settle(primary) { refresh() }
        val shown = settle(source) { refresh() }.comparison
        server.unavailable = true

        val state = settle(source) { refresh() }

        assertNotNull(state.error)
        assertEquals(shown, state.comparison)
    }

    @Test
    fun aNewClaimThatFailsLeavesNoEarlierCode() {
        claimed()
        settle(source) { refresh() }
        assertNotNull(settle(primary) { refresh() }.comparison)

        val state = settle(primary) { readQr(null) }

        assertNotNull(state.error)
        assertNull(state.comparison)
        assertFalse(state.readyToApprove)
    }

    @Test
    fun aLinkSavedBeforeTheComparisonIsNeverVerifiedAndIsNotDeleted() {
        val saved = sourceLinkFixture()
        val legacy =
            LinkedSource(
                saved.offer,
                PairingExchange(
                    saved.exchange.transcript,
                    saved.exchange.sourcePublicKey,
                    saved.exchange.primaryPublicKey,
                    1,
                    null,
                    SOURCE_DEVICE,
                ),
                saved.approval,
            )
        val authority = SourceLinkRecordingAuthority(legacy)
        val progress =
            SourceLinkProgressGateway().apply { progressReply = { PairingResult.Success(liveSourceProgress()) } }
        val connections =
            sourceLinkConnections(SourceLinkScriptedGateway(), authority, progress, SourceLinkFixedKeys(true))

        val model = PairingViewModel(connections, null)
        val reading = awaitSourceValue({ model.sourceReading }) { it != null }

        assertEquals(SourceLinkReading.NotVerified, reading)
        assertNotNull(model.sourceLink, "the link still opens, so the user can remove it")
        assertEquals(0, authority.clearCalls.get())
        assertNotNull(authority.current)
    }

    // A server that can be told to lie. Signatures are digests of the signed bytes, so they bind what was signed.
    @Suppress("TooManyFunctions") // The fake implements the whole gateway.
    private class FakeServer : PairingGateway {
        val offer = PairingOffer("challenge", "fp-source", FAR)
        var device = SOURCE_DEVICE
        var commitment: String? = null
        var sourceNonce: PairingNonce? = null
        var primaryNonce: PairingNonce? = null
        var primaryKey: String? = null
        var confirmations = 0
        var approvals = 0
        var cancellations = 0
        var failNextPrimaryReveal = false
        var unavailable = false
        val primaryNoncesSent = mutableListOf<PairingNonce>()
        var sourceSignedWith: String? = null
        var approvalSignedWith: String? = null
        private var sourceProof: String? = null
        private var approval: PairingApproval? = null

        fun exchange() =
            PairingExchange(
                PairingTranscript(
                    offer,
                    "account",
                    PairingParty("source-device", "fp-source"),
                    PairingParty("primary-device", "fp-primary"),
                ),
                "source-key",
                primaryKey ?: "primary-key",
                1,
                sourceProof,
                device,
                commitment,
                sourceNonce,
                primaryNonce,
            )

        fun expectedSignature(purpose: PairingPurpose): String {
            val nonces = PairingNonces(PairingNonce("1".repeat(HEX)), PairingNonce("2".repeat(HEX)))
            val bytes = PairingComparison.agreed(exchange().terms, nonces, purpose)
            return runBlocking { PhoneKeys("any").sign(bytes) }
        }

        override suspend fun createOffer(
            sourcePublicKey: String,
            device: SourceDevice,
        ) = PairingResult.Success(SourcePairingOffer(offer, "credential", "1234-5678"))

        override suspend fun claim(
            accessToken: String,
            offer: PairingOffer,
            primaryPublicKey: String,
            commitment: String,
        ): PairingResult<PairingExchange> {
            primaryKey = primaryPublicKey
            this.commitment = commitment
            return PairingResult.Success(exchange())
        }

        override suspend fun claimManual(
            accessToken: String,
            code: String,
            primaryPublicKey: String,
            commitment: String,
        ) = claim(accessToken, offer, primaryPublicKey, commitment)

        override suspend fun revealSource(
            offer: SourcePairingOffer,
            nonce: PairingNonce,
        ): PairingResult<Unit> {
            sourceNonce = sourceNonce ?: nonce
            return PairingResult.Success(Unit)
        }

        override suspend fun revealPrimary(
            accessToken: String,
            challengeId: String,
            nonce: PairingNonce,
        ): PairingResult<Unit> {
            primaryNoncesSent += nonce
            if (failNextPrimaryReveal) {
                failNextPrimaryReveal = false
                return PairingResult.Unavailable
            }
            primaryNonce = primaryNonce ?: nonce
            return PairingResult.Success(Unit)
        }

        private fun progress() = PairingProgress(commitment?.let { exchange() }, approval, null, null, emptyList())

        private fun reply(): PairingResult<PairingProgress> {
            if (unavailable) return PairingResult.Unavailable
            return PairingResult.Success(progress())
        }

        override suspend fun sourceProgress(offer: SourcePairingOffer) = reply()

        override suspend fun primaryProgress(
            accessToken: String,
            challengeId: String,
        ) = reply()

        override suspend fun confirmSource(
            offer: SourcePairingOffer,
            signature: String,
        ): PairingResult<Unit> {
            confirmations++
            sourceSignedWith = signature
            sourceProof = signature
            return PairingResult.Success(Unit)
        }

        override suspend fun cancelSource(offer: SourcePairingOffer): PairingResult<SourceCancellation> {
            cancellations++
            return PairingResult.Success(SourceCancellation.Cancelled)
        }

        override suspend fun approve(
            accessToken: String,
            offer: PairingOffer,
            approval: PairingApproval,
        ): PairingResult<Unit> {
            approvals++
            approvalSignedWith = approval.confirmationSignature
            this.approval = approval
            return PairingResult.Success(Unit)
        }

        override suspend fun updateSourceConsent(
            offer: SourcePairingOffer,
            consent: SourceConsent,
            signature: String,
        ): PairingResult<Unit> = PairingResult.Unavailable

        override suspend fun sourceEligibility(accessToken: String): SourceEligibilityResult = error("unused")
    }

    private class PhoneKeys(
        private val key: String,
    ) : PairingDeviceKeys {
        override suspend fun publicKey(): String = key

        override suspend fun sign(bytes: ByteArray): String = "sig-" + sha(bytes).take(HEX_PREFIX)

        override fun fingerprint(publicKey: String): String = "fp-" + publicKey.removeSuffix("-key")

        override fun verify(
            publicKey: String,
            bytes: ByteArray,
            signature: String,
        ): Boolean = signature == "sig-" + sha(bytes).take(HEX_PREFIX)

        override fun digest(bytes: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(bytes)

        private fun sha(bytes: ByteArray) = digest(bytes).joinToString("") { "%02x".format(it) }
    }

    private companion object {
        const val HEX = 64
        const val JOB_END_MILLIS = 50L
        const val HEX_PREFIX = 16
        val FAR: Instant = Instant.parse("2100-01-01T00:00:00Z")
        val SOURCE_DEVICE = SourceDevice("Google Pixel 8", "14")

        fun connections(
            role: String,
            server: FakeServer,
            seed: Int,
            authority: SourceLinkRecordingAuthority = SourceLinkRecordingAuthority(null),
        ) = sourceLinkConnections(
            links = SourceLinkScriptedGateway(),
            authority = authority,
            progress = SourceLinkProgressGateway(),
            keys = PhoneKeys("$role-key"),
        ).let {
            PairingConnections(
                gateway = server,
                keys = it.keys,
                sourceDevice = SOURCE_DEVICE,
                newNonce = { PairingNonce(seed.toString().repeat(HEX)) },
                authority = it.authority,
                qr = it.qr,
                links = it.links,
                deviceConfirmation = it.deviceConfirmation,
                transfer = it.transfer,
                deliveryKeys = it.deliveryKeys,
                deliveryEvents = it.deliveryEvents,
                deliveryWake = emptyFlow(),
            )
        }
    }
}
