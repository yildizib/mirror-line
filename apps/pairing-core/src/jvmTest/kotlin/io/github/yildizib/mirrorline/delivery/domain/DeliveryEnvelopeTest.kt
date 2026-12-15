package io.github.yildizib.mirrorline.delivery.domain

import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.Signature
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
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
            SharingPermission.ViewStatus,
        )

    @Test
    fun canonicalBytesMatchIndependentFixture() {
        val associatedDataHash = digest(header.associatedData())
        assertEquals("644621ea5b39cb478806af13733fbb2f021922a1e10dbe0c0aa6ce37ce7a5f5e", associatedDataHash)
        val signedBytes = envelope().signedBytes()
        assertEquals("da0188182703e92a32a67129485e8f80c2d08b5bfb9ecb19f8d57bfb0e7b27a7", digest(signedBytes))
    }

    @Test
    fun bindsRecipientAndPurposeToSignatureInput() {
        val original = envelope().signedBytes()
        val keys = KeyPairGenerator.getInstance("Ed25519").generateKeyPair()
        val signer = Signature.getInstance("Ed25519")
        signer.initSign(keys.private)
        signer.update(original)
        val signature = signer.sign()
        val changedRecipient = header.copy(recipientId = header.messageId)
        val changedPurpose = header.copy(purpose = DeliveryPurpose.Action)
        val changedPermission = header.copy(permission = SharingPermission.ViewSms)
        val verifier = Signature.getInstance("Ed25519")
        verifier.initVerify(keys.public)
        verifier.update(original)
        assertTrue(verifier.verify(signature))
        for (changed in listOf(changedRecipient, changedPurpose, changedPermission)) {
            verifier.update(envelope(changed).signedBytes())
            assertFalse(verifier.verify(signature))
        }
    }

    @Test
    fun statusPayloadMustMatchSignedEventCategory() {
        val status = StatusDeliveryEvent.encode()
        assertTrue(StatusDeliveryEvent.matches(header, status))
        assertFalse(StatusDeliveryEvent.matches(header.copy(permission = SharingPermission.ViewSms), status))
        assertFalse(StatusDeliveryEvent.matches(header.copy(purpose = DeliveryPurpose.Action), status))
        assertFalse(StatusDeliveryEvent.matches(header, "different operation".encodeToByteArray()))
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
