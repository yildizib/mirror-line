package io.github.yildizib.mirrorline.client.localization

import androidx.compose.runtime.staticCompositionLocalOf
import kotlin.time.Instant

/** Languages the app ships copy for. A new one needs an entry here and a resource qualifier. */
enum class AppLanguage(
    val tag: String?,
    val autonym: String?,
) {
    System(null, null),
    English("en", "English"),
    Turkish("tr", "Türkçe"),
    ;

    companion object {
        fun fromTag(tag: String?): AppLanguage {
            val language = tag?.substringBefore('-')?.lowercase()
            return entries.firstOrNull { it.tag != null && it.tag == language } ?: System
        }
    }
}

/** Per-device language override, owned by the platform host. */
interface LanguageSettings {
    val selected: AppLanguage

    fun select(language: AppLanguage)
}

/** Locale-aware presentation formats, supplied by the platform host. */
interface LocaleFormats {
    fun timestamp(at: Instant): String

    fun percent(value: Int): String
}

private object InvariantFormats : LocaleFormats {
    override fun timestamp(at: Instant): String = at.toString()

    override fun percent(value: Int): String = "$value%"
}

val LocalLocaleFormats = staticCompositionLocalOf<LocaleFormats> { InvariantFormats }
