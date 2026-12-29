package io.github.yildizib.mirrorline.pairing.domain

/** What a Source says about itself. The Source signs it, which proves who wrote it, not that it is true. */
data class SourceDevice(
    val model: String,
    val androidVersion: String,
) {
    init {
        require(isClean(model, MODEL_BYTES) && isClean(androidVersion, VERSION_BYTES))
    }

    companion object {
        private const val MODEL_BYTES = 48
        private const val VERSION_BYTES = 16
        private const val UNKNOWN = "Android"
        private val hidden =
            setOf(
                CharCategory.CONTROL,
                CharCategory.FORMAT,
                CharCategory.LINE_SEPARATOR,
                CharCategory.PARAGRAPH_SEPARATOR,
                CharCategory.SURROGATE,
                CharCategory.PRIVATE_USE,
            )

        fun of(
            manufacturer: String,
            model: String,
            androidVersion: String,
        ): SourceDevice {
            val maker = clean(manufacturer, MODEL_BYTES).replaceFirstChar(Char::uppercaseChar)
            val name = clean(model, MODEL_BYTES)
            val full = if (name.startsWith(maker, ignoreCase = true)) name else "$maker $name"
            val version = clean(androidVersion, VERSION_BYTES)
            return SourceDevice(clean(full, MODEL_BYTES).ifEmpty { UNKNOWN }, version.ifEmpty { "?" })
        }

        private fun clean(
            text: String,
            limit: Int,
        ): String {
            val visible = text.map { if (it.isWhitespace()) ' ' else it }.filterNot { it.category in hidden }
            val words = visible.joinToString("").split(' ').filter(String::isNotEmpty)
            var result = words.joinToString(" ")
            while (result.encodeToByteArray().size > limit) result = result.dropLast(1)
            return result.trimEnd()
        }

        private fun isClean(
            text: String,
            limit: Int,
        ): Boolean = text.isNotEmpty() && clean(text, limit) == text
    }
}
