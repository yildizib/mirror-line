package io.github.yildizib.mirrorline.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingClaimPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class PairingConfirmationTest {
    private val start = Instant.parse("2026-12-15T10:00:00Z")
    private val expiry = PairingClaimPolicy.expiresAt(start)
    private val validUntil = start + 5.minutes
    private val offer = PairingOffer("one", "source-key", expiry)
    private val pending = PendingPairing(offer, start)
    private val source = PairingParty("source", "source-key")
    private val primary = PairingParty("primary", "primary-key")
    private val transcript = PairingTranscript(offer, "account", source, primary)
    private val service = PairingConfirmation { keyId, bytes, signature -> signature == sign(keyId, bytes) }

    @Test
    fun `claim rejects a tampered offer and expires at the deadline`() {
        assertNotNull(service.claim(pending, transcript, start))
        assertNull(service.claim(pending, transcript.copy(source = primary), start))
        assertNull(service.claim(pending, transcript, expiry))
        val tampered = PendingPairing(offer.copy(expiresAt = expiry + 1.minutes), start)
        assertNull(service.claim(tampered, transcript, start))
    }

    @Test
    fun `each party signs its own purpose before the empty grant is authorized`() {
        val claim = assertNotNull(service.claim(pending, transcript, start))
        val proof = PairingEncoding.transcript(transcript, PairingPurpose.SourceConfirmation)
        assertNull(service.confirmSource(claim, sign(primary.keyId, proof), start))
        assertNull(service.confirmSource(claim, sign(source.keyId, proof), expiry))
        val confirmed = assertNotNull(service.confirmSource(claim, sign(source.keyId, proof), start))
        val primaryProof = sign(primary.keyId, PairingEncoding.transcript(transcript, PairingPurpose.PrimaryApproval))
        val signedGrant = sign(primary.keyId, PairingEncoding.emptySourceAuthorization(transcript, 1, validUntil))
        assertFalse(service.authorize(confirmed, PairingApproval(1, start, primaryProof, signedGrant), start))
        assertFalse(service.authorize(confirmed, PairingApproval(1, validUntil, "wrong-purpose", signedGrant), start))
        assertFalse(service.authorize(confirmed, PairingApproval(2, validUntil, primaryProof, signedGrant), start))
        assertFalse(service.authorize(confirmed, PairingApproval(1, validUntil, primaryProof, signedGrant), expiry))
        assertTrue(service.authorize(confirmed, PairingApproval(1, validUntil, primaryProof, signedGrant), start))
    }

    @Test
    fun `authorize accepts an approval only before its validUntil instant while the claim window is open`() {
        val approvalEnd = start + 2.minutes
        val claim = assertNotNull(service.claim(pending, transcript, start))
        val proof = PairingEncoding.transcript(transcript, PairingPurpose.SourceConfirmation)
        val confirmed = assertNotNull(service.confirmSource(claim, sign(source.keyId, proof), start))
        val primaryProof = sign(primary.keyId, PairingEncoding.transcript(transcript, PairingPurpose.PrimaryApproval))
        val signedGrant = sign(primary.keyId, PairingEncoding.emptySourceAuthorization(transcript, 1, approvalEnd))
        val approval = PairingApproval(1, approvalEnd, primaryProof, signedGrant)
        assertTrue(service.authorize(confirmed, approval, approvalEnd - 1.milliseconds))
        assertFalse(service.authorize(confirmed, approval, approvalEnd))
        assertFalse(service.authorize(confirmed, approval, approvalEnd + 1.seconds))
    }

    private fun sign(
        keyId: String,
        bytes: ByteArray,
    ): String = "$keyId:${bytes.toHexString()}"
}
