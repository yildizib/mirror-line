package io.github.yildizib.mirrorline

import android.app.Activity
import android.app.LocaleManager
import android.content.Context
import android.content.res.Configuration
import android.content.res.Resources
import android.os.Build
import android.os.LocaleList
import io.github.yildizib.mirrorline.client.localization.AppLanguage
import io.github.yildizib.mirrorline.client.localization.LanguageSettings

private const val PREFERENCES = "app-language"
private const val LANGUAGE_TAG = "tag"

/**
 * Android 13 and later store the override in the system. Earlier releases keep it in a dedicated
 * preference file and apply it to each activity context; account and link storage are not touched.
 */
internal class AndroidLanguageSettings(
    private val activity: Activity,
) : LanguageSettings {
    override val selected: AppLanguage
        get() =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val locales = activity.getSystemService(LocaleManager::class.java).applicationLocales
                AppLanguage.fromTag(locales.toLanguageTags())
            } else {
                AppLanguage.fromTag(storedTag(activity))
            }

    override fun select(language: AppLanguage) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.getSystemService(LocaleManager::class.java).applicationLocales =
                LocaleList.forLanguageTags(language.tag.orEmpty())
        } else {
            preferences(activity).edit().putString(LANGUAGE_TAG, language.tag).apply()
            activity.recreate()
        }
    }

    companion object {
        /** Returns the context an activity must attach so resources follow the stored override. */
        fun localized(base: Context): Context {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) return base
            val override = storedTag(base)?.let(LocaleList::forLanguageTags)
            // Compose resources read the process default locale, not the context configuration.
            LocaleList.setDefault(override ?: Resources.getSystem().configuration.locales)
            return override?.let { locales ->
                val configuration = Configuration(base.resources.configuration).apply { setLocales(locales) }
                base.createConfigurationContext(configuration)
            } ?: base
        }

        private fun preferences(context: Context) = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

        private fun storedTag(context: Context): String? = preferences(context).getString(LANGUAGE_TAG, null)
    }
}
