package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import kotlinx.coroutines.runBlocking
import org.bouncycastle.jce.provider.BouncyCastleProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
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
    fun aFirstProtocolQrIsRefused() {
        val id = UUID.randomUUID().toString()

        fun qr(format: String): android.graphics.Bitmap {
            val key = "ab".repeat(32)
            val payload = """{"format":"$format","id":"$id","key":"$key","expires":"2026-12-15T10:03:00Z"}"""
            val matrix =
                com.google.zxing.qrcode
                    .QRCodeWriter()
                    .encode(payload, com.google.zxing.BarcodeFormat.QR_CODE, 512, 512)
            val pixels = IntArray(512 * 512) { if (matrix[it % 512, it / 512]) 0xFF000000.toInt() else -1 }
            return android.graphics.Bitmap.createBitmap(pixels, 512, 512, android.graphics.Bitmap.Config.ARGB_8888)
        }
        assertEquals(null, PairingQrCodec.read(qr("mirrorline-pairing/1")))
        assertEquals(id, PairingQrCodec.read(qr("mirrorline-pairing/2"))?.challengeId)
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
            // Explicit provider: the default Ed25519 lookup can resolve to the Android Keystore, which varies by API.
            val provider = BouncyCastleProvider()
            val decoded = KeyFactory.getInstance("Ed25519", provider).generatePublic(keySpec)
            val verifier = Signature.getInstance("Ed25519", provider)
            verifier.initVerify(decoded)
            verifier.update(message)
            assertTrue(verifier.verify(decoder.decode(signature)))
        }
    }
}
