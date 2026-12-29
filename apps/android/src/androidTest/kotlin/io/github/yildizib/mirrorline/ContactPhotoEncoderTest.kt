package io.github.yildizib.mirrorline

import android.graphics.Bitmap
import android.graphics.Color
import android.util.Log
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import kotlin.random.Random

/** Synthetic images only. Sizes are logged as counts, never as image content. */
class ContactPhotoEncoderTest {
    private fun bitmap(
        width: Int,
        height: Int,
        noisy: Boolean,
    ): Bitmap {
        val random = Random(7)
        val pixels =
            IntArray(width * height) {
                if (noisy) {
                    Color.rgb(random.nextInt(256), random.nextInt(256), random.nextInt(256))
                } else {
                    Color.rgb(it % width * 255 / width, it / width * 255 / height, 90)
                }
            }
        return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
    }

    private fun jpeg(bitmap: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 95, out)
        return out.toByteArray()
    }

    private fun assertWithinCaps(
        photo: ContactPhoto,
        label: String,
    ) {
        Log.i("ContactPhotoEncoderTest", "$label: ${photo.width}x${photo.height} ${photo.bytes.size} bytes")
        assertEquals("image/jpeg", photo.mimeType)
        assertTrue(photo.fitsSendBudget)
        assertTrue(photo.width <= 128 && photo.height <= 128)
    }

    private fun report(
        photo: ContactPhoto?,
        label: String,
    ) {
        if (photo == null) Log.i("ContactPhotoEncoderTest", "$label: skipped") else assertWithinCaps(photo, label)
    }

    @Test
    fun aTypicalThumbnailBecomesASmallSquareJpeg() {
        val photo = checkNotNull(ContactPhotoEncoder.encode(jpeg(bitmap(96, 96, noisy = false))))
        assertWithinCaps(photo, "smooth 96x96")
        assertEquals(photo.width, photo.height)
        assertTrue(photo.bytes.size < 8 * 1024)
    }

    @Test
    fun aLargeNoisyPhotoStaysUnderTheSendBudgetOrIsSkipped() {
        val encoded = ContactPhotoEncoder.encode(jpeg(bitmap(1200, 1600, noisy = true)))
        report(encoded, "noisy 1200x1600")
        val noisySmall = ContactPhotoEncoder.encode(jpeg(bitmap(96, 96, noisy = true)))
        report(noisySmall, "noisy 96x96")
    }

    @Test
    fun aNonSquareImageIsCroppedToASquare() {
        val photo = checkNotNull(ContactPhotoEncoder.encode(jpeg(bitmap(300, 100, noisy = false))))
        assertWithinCaps(photo, "smooth 300x100")
        assertEquals(photo.width, photo.height)
    }

    @Test
    fun aSmallImageIsNotEnlarged() {
        val photo = checkNotNull(ContactPhotoEncoder.encode(jpeg(bitmap(40, 40, noisy = false))))
        assertEquals(40, photo.width)
    }

    @Test
    fun undecodableOrEmptyBytesGiveNoPhoto() {
        assertNull(ContactPhotoEncoder.encode(ByteArray(0)))
        assertNull(ContactPhotoEncoder.encode(byteArrayOf(1, 2, 3, 4, 5)))
    }

    @Test
    fun anImageWithAnAbsurdPixelCountIsRefusedBeforeDecoding() {
        val png =
            ByteArrayOutputStream()
                .also {
                    Bitmap.createBitmap(6000, 6000, Bitmap.Config.ALPHA_8).compress(Bitmap.CompressFormat.PNG, 100, it)
                }.toByteArray()
        assertNull(ContactPhotoEncoder.encode(png))
    }
}
