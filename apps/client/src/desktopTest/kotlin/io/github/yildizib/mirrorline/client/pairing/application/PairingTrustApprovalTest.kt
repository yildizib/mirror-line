package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.application.ComparedPairing
import io.github.yildizib.mirrorline.pairing.application.PairingDigest
import io.github.yildizib.mirrorline.pairing.application.PrimaryRound
import io.github.yildizib.mirrorline.pairing.domain.PairingLinkPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class PairingTrustApprovalTest {
    private val now = Instant.parse("2026-12-16T10:00:00Z")
    private val offer = PairingOffer("challenge-1", "source-key", now + 3.minutes)
    private val source = PairingParty("source", "source-key")
    private val primary = PairingParty("primary", "primary-key")
    private val transcript = PairingTranscript(offer, "account", source, primary)
    private val sourceNonce = PairingNonce("a".repeat(HEX))
    private val primaryNonce = PairingNonce("b".repeat(HEX))
    private val exchange =
        PairingExchange(
            transcript = transcript,
            sourcePublicKey = "source-key",
            primaryPublicKey = "primary-key",
            revision = 1,
            sourceProof = SIGNATURE,
            sourceDevice = DEVICE,
            commitment = "c".repeat(HEX),
            sourceNonce = sourceNonce,
            primaryNonce = primaryNonce,
        )

    private fun compared(
        terms: PairingExchange = exchange,
        nonce: PairingNonce = sourceNonce,
    ): ComparedPairing {
        val round = PrimaryRound(primaryNonce, PairingDigest { it })
        checkNotNull(round.reveal(terms.terms, nonce))
        return checkNotNull(round.compare())
    }

    @Test
    fun signApprovalSetsA90DayValidityFromThePrimaryClock() =
        runBlocking {
            val trust = PairingTrust(FixedKeys("primary-key"), now = { now })

            val approval = assertNotNull(trust.signApproval(compared(), exchange))

            assertEquals(now + 90.days, approval.validUntil)
            assertEquals(now + PairingLinkPolicy.approvalValidity, approval.validUntil)
        }

    @Test
    fun approvalAndConfirmationRefuseTermsOrNoncesThatWereNotCompared() =
        runBlocking {
            val trust = PairingTrust(FixedKeys("primary-key"), now = { now })
            val agreed = compared()
            val changedDevice = exchange.copyWith(sourceDevice = SourceDevice("Evil Phone", "14"))
            val changedNonce = exchange.copyWith(sourceNonce = PairingNonce("d".repeat(HEX)))
            val missingNonce = exchange.copyWith(primaryNonce = null)

            assertNull(trust.signApproval(agreed, changedDevice))
            assertNull(trust.signApproval(agreed, changedNonce))
            assertNull(trust.signApproval(agreed, missingNonce))
            assertNull(trust.confirmSource(agreed, changedDevice))
            assertNull(trust.confirmSource(agreed, changedNonce))
        }

    @Test
    fun aLinkSavedWithoutNoncesIsNeverVerified() {
        val trust = PairingTrust(FixedKeys("primary-key"), now = { now })
        val legacy = exchange.copyWith(sourceNonce = null, primaryNonce = null)
        val approval =
            io.github.yildizib.mirrorline.pairing.application
                .PairingApproval(1, now + 1.days, SIGNATURE, SIGNATURE)

        assertEquals(true, trust.verifyLinked(exchange, approval))
        assertEquals(false, trust.verifyLinked(legacy, approval, requireCurrent = false))
        assertEquals(false, trust.hasSourceProof(legacy))
    }

    @Test
    fun aLinkIsNotVerifiedWhenAKeyDoesNotMatchItsKeyId() {
        val trust = PairingTrust(FixedKeys("primary-key"), now = { now })
        val approval =
            io.github.yildizib.mirrorline.pairing.application
                .PairingApproval(1, now + 1.days, SIGNATURE, SIGNATURE)
        val attacker =
            PairingExchange(
                transcript,
                "source-key",
                "attacker-key",
                1,
                SIGNATURE,
                DEVICE,
                "c".repeat(HEX),
                sourceNonce,
                primaryNonce,
            )
        val otherSource =
            PairingExchange(
                transcript,
                "attacker-key",
                "primary-key",
                1,
                SIGNATURE,
                DEVICE,
                "c".repeat(HEX),
                sourceNonce,
                primaryNonce,
            )

        assertEquals(false, trust.verifyLinked(attacker, approval))
        assertEquals(false, trust.verifyLinked(otherSource, approval))
        assertEquals(true, trust.verifyLinked(exchange, approval))
    }

    private fun PairingExchange.copyWith(
        sourceDevice: SourceDevice = this.sourceDevice,
        sourceNonce: PairingNonce? = this.sourceNonce,
        primaryNonce: PairingNonce? = this.primaryNonce,
    ) = PairingExchange(
        transcript,
        sourcePublicKey,
        primaryPublicKey,
        revision,
        sourceProof,
        sourceDevice,
        commitment,
        sourceNonce,
        primaryNonce,
    )

    private class FixedKeys(
        private val publicKey: String,
    ) : PairingDeviceKeys {
        override suspend fun publicKey(): String = publicKey

        override suspend fun sign(bytes: ByteArray): String = SIGNATURE

        override fun fingerprint(publicKey: String): String = publicKey

        override fun verify(
            publicKey: String,
            bytes: ByteArray,
            signature: String,
        ): Boolean = signature == SIGNATURE

        override fun digest(bytes: ByteArray): ByteArray = bytes
    }

    private companion object {
        const val SIGNATURE = "signature"
        const val HEX = 64
        val DEVICE = SourceDevice("Google Pixel 8", "14")
    }
}
