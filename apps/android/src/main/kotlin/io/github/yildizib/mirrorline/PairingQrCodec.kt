package io.github.yildizib.mirrorline

import android.graphics.Bitmap
import android.graphics.Color
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import com.google.zxing.qrcode.QRCodeWriter
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import org.json.JSONException
import org.json.JSONObject
import java.util.UUID
import kotlin.time.Instant

private const val QR_VERSION = "mirrorline-pairing/1"
private const val QR_SIZE = 512
private const val MAX_SCAN_SIZE = 2048
private const val MAX_PAYLOAD_LENGTH = 320
private val keyPattern = Regex("[a-f0-9]{64}")

internal object PairingQrCodec {
    fun render(offer: PairingOffer): Bitmap {
        val payload =
            JSONObject()
                .put("format", QR_VERSION)
                .put("id", offer.challengeId)
                .put("key", offer.sourceKeyId)
                .put("expires", offer.expiresAt.toString())
        val matrix = QRCodeWriter().encode(payload.toString(), BarcodeFormat.QR_CODE, QR_SIZE, QR_SIZE)
        val pixels =
            IntArray(QR_SIZE * QR_SIZE) { index ->
                if (matrix[index % QR_SIZE, index / QR_SIZE]) Color.BLACK else Color.WHITE
            }
        return Bitmap.createBitmap(pixels, QR_SIZE, QR_SIZE, Bitmap.Config.ARGB_8888)
    }

    fun read(bitmap: Bitmap): PairingOffer? {
        val width = bitmap.width
        val height = bitmap.height
        if (width > MAX_SCAN_SIZE || height > MAX_SCAN_SIZE) return null
        val pixels = IntArray(width * height)
        bitmap.getPixels(pixels, 0, width, 0, 0, width, height)
        val image = BinaryBitmap(HybridBinarizer(RGBLuminanceSource(width, height, pixels)))
        val payload = decode(image, DecodeHintType.TRY_HARDER) ?: decode(image, DecodeHintType.PURE_BARCODE)
        return payload?.let(::parse)
    }

    private fun decode(
        image: BinaryBitmap,
        hint: DecodeHintType,
    ): String? =
        try {
            QRCodeReader().decode(image, mapOf(hint to true)).text
        } catch (_: ReaderException) {
            null
        }

    private fun parse(payload: String): PairingOffer? {
        if (payload.length > MAX_PAYLOAD_LENGTH) return null
        return try {
            val json = JSONObject(payload)
            val id = UUID.fromString(json.getString("id"))
            val key = json.getString("key")
            val expiry = Instant.parse(json.getString("expires"))
            if (json.getString("format") == QR_VERSION && keyPattern.matches(key)) {
                PairingOffer(id.toString(), key, expiry)
            } else {
                null
            }
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}
