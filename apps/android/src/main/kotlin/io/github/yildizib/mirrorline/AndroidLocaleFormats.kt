package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.localization.AppLanguage
import io.github.yildizib.mirrorline.client.localization.LocaleFormats
import java.text.NumberFormat
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.time.Instant
import kotlin.time.toJavaInstant

/** Formats follow the displayed copy, so unsupported languages fall back to English with it. */
internal class AndroidLocaleFormats(
    private val locale: () -> Locale = ::displayLocale,
    private val zone: () -> ZoneId = ZoneId::systemDefault,
) : LocaleFormats {
    override fun timestamp(at: Instant): String =
        DateTimeFormatter
            .ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
            .withLocale(locale())
            .withZone(zone())
            .format(at.toJavaInstant())

    override fun percent(value: Int): String = NumberFormat.getPercentInstance(locale()).format(value / PERCENT)

    private companion object {
        const val PERCENT = 100.0

        fun displayLocale(): Locale {
            val default = Locale.getDefault()
            val supported = AppLanguage.fromTag(default.toLanguageTag()) != AppLanguage.System
            return if (supported) default else Locale.ENGLISH
        }
    }
}
