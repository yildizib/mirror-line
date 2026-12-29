package io.github.yildizib.mirrorline.contacts.domain

private val bidiControls = setOf('\u061C', '\u200E', '\u200F') + ('\u202A'..'\u202E') + ('\u2066'..'\u2069')
private val jpegSignature = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte())
private val pngSignature = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)

/** A small contact picture. The Source sends at most [SEND_BYTES]; the Main accepts at most [MAX_BYTES]. */
class ContactPhoto(
    val mimeType: String,
    val width: Int,
    val height: Int,
    val bytes: ByteArray,
) {
    init {
        require(isValid(mimeType, width, height, bytes))
    }

    val fitsSendBudget: Boolean get() = bytes.size <= SEND_BYTES

    override fun equals(other: Any?): Boolean =
        other is ContactPhoto &&
            mimeType == other.mimeType && width == other.width && height == other.height &&
            bytes.contentEquals(other.bytes)

    override fun hashCode(): Int = 31 * (31 * (31 * mimeType.hashCode() + width) + height) + bytes.contentHashCode()

    // Pixels are personal data: never print them.
    override fun toString(): String = "ContactPhoto(redacted)"

    companion object {
        const val MAX_DIMENSION = 256
        const val SEND_BYTES = 16 * 1024
        const val MAX_BYTES = 32 * 1024

        fun orNull(
            mimeType: String,
            width: Int,
            height: Int,
            bytes: ByteArray,
        ): ContactPhoto? {
            val valid = isValid(mimeType, width, height, bytes)
            return if (valid) ContactPhoto(mimeType, width, height, bytes) else null
        }

        private fun isValid(
            mimeType: String,
            width: Int,
            height: Int,
            bytes: ByteArray,
        ): Boolean {
            val signature =
                when (mimeType) {
                    "image/jpeg" -> jpegSignature
                    "image/png" -> pngSignature
                    else -> return false
                }
            return width in 1..MAX_DIMENSION && height in 1..MAX_DIMENSION &&
                bytes.size in (signature.size + 1)..MAX_BYTES &&
                signature.indices.all { bytes[it] == signature[it] }
        }
    }
}

/** The saved name, and optional photo, that a phone holds for one number. The number is the identity, not the name. */
data class ContactCard(
    val name: String,
    val photo: ContactPhoto?,
) {
    init {
        require(cleanName(name) == name)
    }

    // Names are personal data: never print them.
    override fun toString(): String = "ContactCard(redacted)"

    companion object {
        const val MAX_NAME_CHARS = 128

        /** Removes control and bidirectional characters, trims, caps the length and rejects an empty result. */
        fun cleanName(raw: String): String? {
            val kept = raw.filterNot { it.isISOControl() || it in bidiControls }.trim()
            val end = if (kept.length > MAX_NAME_CHARS && kept[MAX_NAME_CHARS - 1].isHighSurrogate()) 1 else 0
            return kept.take(MAX_NAME_CHARS - end).trim().ifEmpty { null }
        }

        fun orNull(
            rawName: String,
            photo: ContactPhoto?,
        ): ContactCard? = cleanName(rawName)?.let { ContactCard(it, photo) }
    }
}
