package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.bouncycastle.jce.provider.BouncyCastleProvider
import java.security.KeyFactory
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
import java.util.UUID
import kotlin.time.Instant

class AndroidPairingKeysTest {
    @Test
    fun pairingQrPreservesTheOfferBinding() {
        val offer = PairingOffer(UUID.randomUUID().toString(), "ab".repeat(32), Instant.parse("2026-12-15T10:03:00Z"))
        assertEquals(offer, PairingQrCodec.read(PairingQrCodec.render(offer)))
        val foreign = offer.copy(sourceKeyId = "not-a-key")
        assertEquals(null, PairingQrCodec.read(PairingQrCodec.render(foreign)))
    }

    @Test
    fun keySurvivesReopeningAndProducesAStandardEd25519Signature() {
        runBlocking {
            val context = InstrumentationRegistry.getInstrumentation().targetContext
            val keys = AndroidPairingKeys(context)
            val publicKey = keys.publicKey()
            assertEquals(publicKey, AndroidPairingKeys(context).publicKey())

            val message = "pairing fixture".encodeToByteArray()
            val signature = keys.sign(message)
            assertTrue(keys.verify(publicKey, message, signature))
            assertFalse(keys.verify(publicKey, "modified pairing fixture".encodeToByteArray(), signature))

            val decoder = Base64.getUrlDecoder()
            val keySpec = X509EncodedKeySpec(decoder.decode(publicKey))
            // Explicit provider: the default Ed25519 lookup can resolve to the Android Keystore, which has no Ed25519 KeyFactory on every API level.
            val provider = BouncyCastleProvider()
            val decoded = KeyFactory.getInstance("Ed25519", provider).generatePublic(keySpec)
            val verifier = Signature.getInstance("Ed25519", provider)
            verifier.initVerify(decoded)
            verifier.update(message)
            assertTrue(verifier.verify(decoder.decode(signature)))
        }
    }
}
