package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertFalse
import kotlin.time.Instant

class PrimaryTransferTest {
    private val expiry = Instant.parse("2026-12-15T16:03:00Z")
    private val incoming = IncomingPrimary("request", "replacement", "new-key", expiry)

    @Test
    fun possessionProofBindsTheDestinationInstallationAndExpiry() {
        val bytes = PairingEncoding.incomingPrimary(incoming)
        assertFalse(bytes.contentEquals(PairingEncoding.incomingPrimary(incoming.copy(installationId = "different"))))
        val later = incoming.copy(expiresAt = Instant.DISTANT_FUTURE)
        assertFalse(bytes.contentEquals(PairingEncoding.incomingPrimary(later)))
    }

    @Test
    fun approvalBindsSequenceAndCanonicalFrozenTransitions() {
        val context = PrimaryTransferContext("account", "primary", "old-key", 1, linkedMapOf("b" to "2", "a" to "1"))
        val transfer = PrimaryTransfer(incoming, context)
        val bytes = PairingEncoding.primaryTransfer(transfer)
        val reordered = context.copy(frozenTransitions = linkedMapOf("a" to "1", "b" to "2"))
        assertContentEquals(bytes, PairingEncoding.primaryTransfer(transfer.copy(context = reordered)))
        val next = context.copy(sequence = 2)
        assertFalse(bytes.contentEquals(PairingEncoding.primaryTransfer(transfer.copy(context = next))))
        val tampered = context.copy(frozenTransitions = emptyMap())
        assertFalse(bytes.contentEquals(PairingEncoding.primaryTransfer(transfer.copy(context = tampered))))
    }
}
