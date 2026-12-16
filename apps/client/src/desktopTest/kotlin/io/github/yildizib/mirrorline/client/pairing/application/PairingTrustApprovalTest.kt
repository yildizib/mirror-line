package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingLinkPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class PairingTrustApprovalTest {
    private val now = Instant.parse("2026-12-16T10:00:00Z")
    private val offer = PairingOffer("challenge-1", "source-key", now + 3.minutes)
    private val source = PairingParty("source", "source-key")
    private val primary = PairingParty("primary", "primary-key")
    private val transcript = PairingTranscript(offer, "account", source, primary)
    private val exchange =
        PairingExchange(
            transcript = transcript,
            sourcePublicKey = "source-key",
            primaryPublicKey = "primary-key",
            revision = 1,
            sourceProof = SIGNATURE,
        )

    @Test
    fun signApprovalSetsA90DayValidityFromThePrimaryClock() =
        runBlocking {
            val trust = PairingTrust(FixedKeys("primary-key"), now = { now })

            val approval = assertNotNull(trust.signApproval(exchange))

            assertEquals(now + 90.days, approval.validUntil)
            assertEquals(now + PairingLinkPolicy.approvalValidity, approval.validUntil)
        }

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
    }
}
