package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class PairingContractTest {
    private val issuedAt = Instant.parse("2026-12-15T10:00:00Z")
    private val offer = PairingOffer("challenge", "source-key", issuedAt + 3.minutes)
    private val fixture =
        PairingTranscript(
            offer,
            "account",
            PairingParty("source-device", "source-key"),
            PairingParty("primary-device", "primary-key"),
        )

    @Test
    fun `the comparison transcript matches the portable wire fixture`() {
        val expected =
            """
            000000146d6972726f726c696e652f70616972696e672f310000000a636f6d70617269736f6e0000
            00096368616c6c656e676500000014323032362d31322d31355431303a30333a30305a0000000761
            63636f756e7400000006736f757263650000000d736f757263652d6465766963650000000a736f75
            7263652d6b6579000000077072696d6172790000000e7072696d6172792d6465766963650000000b
            7072696d6172792d6b6579
            """.filterNot(Char::isWhitespace)
        assertEquals(expected, PairingEncoding.transcript(fixture, PairingPurpose.Comparison).toHexString())
    }

    @Test
    fun `a changed key account expiry or signing purpose changes the signed bytes`() {
        val comparison = encode(fixture)
        assertNotEquals(comparison, encode(fixture.copy(accountId = "another-account")))
        assertNotEquals(comparison, encode(fixture.copy(primary = fixture.primary.copy(keyId = "different-primary"))))
        assertNotEquals(comparison, encode(fixture.copy(source = fixture.source.copy(keyId = "different-source"))))
        assertNotEquals(comparison, encode(fixture.copy(offer = offer.copy(expiresAt = offer.expiresAt + 1.seconds))))
        assertNotEquals(
            PairingEncoding.transcript(fixture, PairingPurpose.SourceConfirmation).toHexString(),
            PairingEncoding.transcript(fixture, PairingPurpose.PrimaryApproval).toHexString(),
        )
    }

    @Test
    fun `the offer must bind the actual Source without reusing the Primary identity`() {
        assertTrue(fixture.isConsistentWith(offer))
        assertFalse(fixture.isConsistentWith(offer.copy(challengeId = "different-challenge")))
        assertFalse(fixture.copy(source = fixture.source.copy(keyId = "different-source")).isConsistentWith(offer))
        assertFalse(fixture.copy(primary = fixture.source).isConsistentWith(offer))
        assertFalse(fixture.copy(primary = fixture.primary.copy(keyId = fixture.source.keyId)).isConsistentWith(offer))
    }

    @Test
    fun `the three minute interval excludes expiry and time before issuance`() {
        assertEquals(offer.expiresAt, PairingClaimPolicy.expiresAt(issuedAt))
        assertFalse(PairingClaimPolicy.isOpen(issuedAt, issuedAt - 1.seconds))
        assertTrue(PairingClaimPolicy.isOpen(issuedAt, issuedAt))
        assertTrue(PairingClaimPolicy.isOpen(issuedAt, offer.expiresAt - 1.seconds))
        assertFalse(PairingClaimPolicy.isOpen(issuedAt, offer.expiresAt))
    }

    @Test
    fun `authorization binds its revision and validity while comparison uses a fixed width`() {
        val validity = issuedAt + 10.minutes
        val original = PairingEncoding.emptySourceAuthorization(fixture, 1, validity).toHexString()
        assertNotEquals(original, PairingEncoding.emptySourceAuthorization(fixture, 2, validity).toHexString())
        val extendedValidity = PairingEncoding.emptySourceAuthorization(fixture, 1, validity + 1.seconds)
        assertNotEquals(original, extendedValidity.toHexString())
        assertEquals("000F-1020", PairingEncoding.comparisonCode(byteArrayOf(0, 15, 16, 32, 99)))
        assertFailsWith<IllegalArgumentException> { PairingEncoding.comparisonCode(byteArrayOf(0)) }
    }

    private fun encode(transcript: PairingTranscript): String =
        PairingEncoding.transcript(transcript, PairingPurpose.Comparison).toHexString()
}
