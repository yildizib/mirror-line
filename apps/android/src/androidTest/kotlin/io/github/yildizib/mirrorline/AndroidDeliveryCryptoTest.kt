package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.time.Instant

class AndroidDeliveryCryptoTest {
    @Test
    fun recipientKeySurvivesStoreRecreationAndIsScopedToAuthorityGeneration() {
        runBlocking {
            val context = InstrumentationRegistry.getInstrumentation().targetContext
            val signing = AndroidPairingKeys(context)
            val crypto = AndroidDeliveryCrypto(signing)
            val device =
                DeliveryDevice(
                    "00000000-0000-0000-0000-000000000001",
                    "00000000-0000-0000-0000-000000000002",
                    1,
                    checkNotNull(signing.fingerprint(signing.publicKey())),
                )
            val (binding, signature) = AndroidRecipientKeys(context, signing, crypto).proof(device)
            val reopened = AndroidRecipientKeys(context, signing, crypto)
            assertEquals(binding, reopened.proof(device).first)
            assertTrue(signing.verify(signing.publicKey(), binding.signedBytes(), signature))
            assertNotEquals(binding.publicKey, reopened.proof(device.copy(generation = 2)).first.publicKey)
        }
    }

    @Test
    fun encryptsForRecipientAndRejectsTamperedCiphertext() {
        runBlocking {
            val context = InstrumentationRegistry.getInstrumentation().targetContext
            val keys = AndroidPairingKeys(context)
            val crypto = AndroidDeliveryCrypto(keys)
            val recipient = crypto.generateRecipientKey()
            val recipientKey = crypto.publicKey(recipient)
            val now = Instant.parse("2026-12-15T11:59:59Z")
            val header =
                DeliveryHeader(
                    1,
                    "00000000-0000-0000-0000-000000000001",
                    "00000000-0000-0000-0000-000000000002",
                    "00000000-0000-0000-0000-000000000003",
                    0,
                    keys.digest(recipientKey).toHexString(),
                    Instant.parse("2026-12-15T12:00:00Z"),
                    DeliveryPurpose.Event,
                    SharingPermission.ViewStatus,
                )
            val event = "synthetic status event".encodeToByteArray()
            val envelope = crypto.seal(header, recipientKey, event, now)
            val sender = keys.publicKey()
            assertArrayEquals(event, crypto.open(envelope, sender, recipient, now))
            assertNull(crypto.open(envelope, sender, crypto.generateRecipientKey(), now))
            val modified = envelope.ciphertext.copyOf()
            modified[0] = (modified[0].toInt() xor 1).toByte()
            val tampered = DeliveryEnvelope(header, envelope.encapsulatedKey, modified, envelope.signature)
            assertNull(crypto.open(tampered, sender, recipient, now))
        }
    }
}
