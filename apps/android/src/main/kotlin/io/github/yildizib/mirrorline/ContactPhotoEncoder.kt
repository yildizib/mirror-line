package io.github.yildizib.mirrorline

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import java.io.ByteArrayOutputStream

private const val MAX_INPUT_BYTES = 1024 * 1024
private const val MAX_INPUT_PIXELS = 16_000_000L
private val sides = intArrayOf(128, 96, 64)
private val qualities = intArrayOf(80, 65, 50, 35)

/**
 * Turns a contact thumbnail into a small square JPEG that fits the send budget. Re-encoding also drops EXIF and
 * other metadata. Returns null when the image cannot be read or cannot be made small enough.
 */
internal object ContactPhotoEncoder {
    fun encode(source: ByteArray): ContactPhoto? {
        val decoded = if (source.size in 1..MAX_INPUT_BYTES) decode(source) else null
        return decoded?.let { square ->
            try {
                fit(square)
            } finally {
                square.recycle()
            }
        }
    }

    private fun decode(source: ByteArray): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(source, 0, source.size, bounds)
        val width = bounds.outWidth
        val height = bounds.outHeight
        if (width <= 0 || height <= 0 || width.toLong() * height > MAX_INPUT_PIXELS) return null
        var sample = 1
        while (minOf(width, height) / (sample * 2) >= sides.first()) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        return BitmapFactory.decodeByteArray(source, 0, source.size, options)
    }

    private fun fit(image: Bitmap): ContactPhoto? {
        val side = minOf(image.width, image.height)
        val left = (image.width - side) / 2
        val top = (image.height - side) / 2
        val crop = Rect(left, top, left + side, top + side)
        for (target in sides.map { minOf(it, side) }.distinct()) {
            val scaled = Bitmap.createBitmap(target, target, Bitmap.Config.ARGB_8888)
            try {
                Canvas(scaled).apply {
                    drawColor(Color.WHITE)
                    drawBitmap(image, crop, Rect(0, 0, target, target), Paint(Paint.FILTER_BITMAP_FLAG))
                }
                compress(scaled)?.let { return it }
            } finally {
                scaled.recycle()
            }
        }
        return null
    }

    private fun compress(image: Bitmap): ContactPhoto? {
        for (quality in qualities) {
            val out = ByteArrayOutputStream()
            image.compress(Bitmap.CompressFormat.JPEG, quality, out)
            val bytes = out.toByteArray()
            val photo = ContactPhoto.orNull("image/jpeg", image.width, image.height, bytes)
            if (photo?.fitsSendBudget == true) return photo
        }
        return null
    }
}
