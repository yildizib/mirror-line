package io.github.yildizib.mirrorline.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import java.security.MessageDigest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.time.Instant

class ComparisonRoundsTest {
    private val digest = PairingDigest { MessageDigest.getInstance("SHA-256").digest(it) }
    private val offer = PairingOffer("challenge", "source-key", Instant.parse("2026-12-29T10:03:00Z"))
    private val terms =
        PairingTerms(
            PairingTranscript(
                offer,
                "account",
                PairingParty("source-device", "source-key"),
                PairingParty("primary-device", "primary-key"),
            ),
            SourceDevice("Galaxy A54", "14"),
        )
    private val sourceNonce = nonce(1)
    private val primaryNonce = nonce(2)
    private val source = SourceRound(sourceNonce, digest)
    private val primary = PrimaryRound(primaryNonce, digest)
    private val commitment = primary.commitment("primary-key")

    @Test
    fun `an honest exchange gives both phones the same six digits and signed values`() {
        val fromSource = assertNotNull(source.reveal(terms, commitment))
        val fromPrimary = assertNotNull(primary.reveal(terms, fromSource))
        val onSource = assertNotNull(source.compare(fromPrimary))
        val onPrimary = assertNotNull(primary.compare())
        assertEquals(onSource.code, onPrimary.code)
        assertEquals(onSource.nonces, onPrimary.nonces)
        assertEquals(onSource.terms, onPrimary.terms)
        assertEquals(true, Regex("[0-9]{3} - [0-9]{3}").matches(onSource.code))
    }

    @Test
    fun `neither phone shows a code before it has revealed`() {
        assertNull(source.compare(primaryNonce))
        assertNull(primary.compare())
    }

    @Test
    fun `asking again reveals the same nonce but a changed value reveals nothing`() {
        assertEquals(sourceNonce, source.reveal(terms, commitment))
        assertEquals(sourceNonce, source.reveal(terms, commitment))
        assertNull(source.reveal(terms.copy(sourceDevice = SourceDevice("Pixel 8", "14")), commitment))
        assertNull(source.reveal(terms, "0".repeat(64)))
        assertEquals(primaryNonce, primary.reveal(terms, sourceNonce))
        val moved = terms.copy(transcript = terms.transcript.copy(accountId = "other"))
        assertNull(primary.reveal(moved, sourceNonce))
        assertNull(primary.reveal(terms, nonce(9)))
    }

    // The server puts its own key in the Source's view. It knows the Main's code and searches for a nonce
    // that gives the Source the same code, but it had to commit before the Source revealed its nonce.
    @Test
    fun `a server that searches for a matching code cannot open its commitment`() {
        assertNotNull(primary.reveal(terms, sourceNonce))
        val target = assertNotNull(primary.compare()).code
        val serverParty = PairingParty("primary-device", "server-key")
        val fake = terms.copy(transcript = terms.transcript.copy(primary = serverParty))
        val committed = PrimaryRound(nonce(3), digest).commitment("server-key")
        val revealed = assertNotNull(source.reveal(fake, committed))
        val matching =
            generateSequence(4) { it + 1 }.map(::nonce).first {
                val bytes = PairingComparison.agreed(fake, PairingNonces(revealed, it), PairingPurpose.Comparison)
                PairingComparison.code(digest.of(bytes)) == target
            }
        assertNull(source.compare(matching))
    }

    @Test
    fun `every fixed value and purpose changes the signed bytes`() {
        val nonces = PairingNonces(sourceNonce, primaryNonce)
        val transcript = terms.transcript
        val changed =
            listOf(
                terms.copy(sourceDevice = SourceDevice("Galaxy A54", "15")),
                terms.copy(sourceDevice = SourceDevice("Galaxy A55", "14")),
                terms.copy(transcript = transcript.copy(accountId = "other")),
                terms.copy(transcript = transcript.copy(offer = offer.copy(challengeId = "other"))),
                terms.copy(transcript = transcript.copy(source = PairingParty("other", "source-key"))),
                terms.copy(transcript = transcript.copy(primary = PairingParty("primary-device", "other"))),
            ).map { PairingComparison.agreed(it, nonces, PairingPurpose.Comparison) } +
                PairingPurpose.entries.map { PairingComparison.agreed(terms, nonces, it) } +
                PairingComparison.agreed(terms, nonces.copy(source = nonce(7)), PairingPurpose.Comparison) +
                PairingComparison.agreed(terms, nonces.copy(primary = nonce(7)), PairingPurpose.Comparison)
        assertEquals(changed.size, changed.map(ByteArray::toHexString).toSet().size)
    }

    @Test
    fun `codes keep leading zeros and nonces stay out of text`() {
        assertEquals("000 - 007", PairingComparison.code(byteArrayOf(0, 0, 0, 0, 0, 0, 0, 7)))
        assertFailsWith<IllegalArgumentException> { PairingComparison.code(ByteArray(7)) }
        assertFalse(sourceNonce.value in PairingNonces(sourceNonce, primaryNonce).toString())
        for (text in listOf("", "A".repeat(64), "0".repeat(63))) {
            assertFailsWith<IllegalArgumentException> { PairingNonce(text) }
        }
        assertNotEquals(commitment, PrimaryRound(nonce(3), digest).commitment("primary-key"))
    }

    private fun nonce(seed: Int) = PairingNonce(digest.of("nonce-$seed".encodeToByteArray()).toHexString())
}
