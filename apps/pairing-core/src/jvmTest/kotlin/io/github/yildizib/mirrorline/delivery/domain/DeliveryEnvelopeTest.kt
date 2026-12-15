package io.github.yildizib.mirrorline.delivery.domain

import java.security.MessageDigest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue
import kotlin.time.Instant

class DeliveryEnvelopeTest {
    private val now = Instant.parse("2026-12-15T11:59:59Z")
    private val header =
        DeliveryHeader(
            1,
            "00000000-0000-0000-0000-000000000001",
            "00000000-0000-0000-0000-000000000002",
            "00000000-0000-0000-0000-000000000003",
            0,
            "a".repeat(64),
            Instant.parse("2026-12-15T12:00:00Z"),
            DeliveryPurpose.Event,
        )

    @Test
    fun canonicalBytesMatchIndependentFixture() {
        val associatedDataHash = digest(header.associatedData())
        assertEquals("590564791bef12d962289ff46a24bc6a8d8c9ce003b5ae78fbae17ecaa4f069a", associatedDataHash)
        val signedBytes = envelope().signedBytes()
        assertEquals("84076ee989da85f9734a07e4429d7ddb51614167b4140b189c160fa11b9196fa", digest(signedBytes))
    }

    @Test
    fun bindsRecipientAndPurposeToSignatureInput() {
        val original = digest(envelope().signedBytes())
        val changedRecipient = header.copy(recipientId = header.messageId)
        val changedPurpose = header.copy(purpose = DeliveryPurpose.Action)
        assertNotEquals(original, digest(envelope(changedRecipient).signedBytes()))
        assertNotEquals(original, digest(envelope(changedPurpose).signedBytes()))
    }

    @Test
    fun rejectsExpiredOrMalformedEnvelopes() {
        assertTrue(envelope().isValidAt(now))
        assertFalse(envelope().isValidAt(header.expiresAt))
        assertFalse(envelope(header.copy(version = 2)).isValidAt(now))
        assertFalse(envelope(header.copy(authorityGeneration = -1)).isValidAt(now))
        assertFalse(envelope(header.copy(recipientId = header.senderId)).isValidAt(now))
        assertFalse(envelope(header.copy(recipientKeyId = header.recipientKeyId.uppercase())).isValidAt(now))
        assertFalse(DeliveryEnvelope(header, ByteArray(31), ByteArray(16), ByteArray(64)).isValidAt(now))
        assertFalse(DeliveryEnvelope(header, ByteArray(32), ByteArray(15), ByteArray(64)).isValidAt(now))
        assertFalse(DeliveryEnvelope(header, ByteArray(32), ByteArray(16), ByteArray(63)).isValidAt(now))
    }

    private fun envelope(value: DeliveryHeader = header): DeliveryEnvelope =
        DeliveryEnvelope(
            value,
            ByteArray(32),
            ByteArray(16),
            ByteArray(64),
        )

    private fun digest(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(bytes).toHexString()
}
