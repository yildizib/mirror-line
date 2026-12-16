package io.github.yildizib.mirrorline.client.localization

import kotlin.test.Test
import kotlin.test.assertEquals

class AppLanguageTest {
    @Test
    fun supportedPrimaryTagsSelectTheirLanguage() {
        assertEquals(AppLanguage.English, AppLanguage.fromTag("en"))
        assertEquals(AppLanguage.Turkish, AppLanguage.fromTag("tr"))
    }

    @Test
    fun regionSubtagsAreIgnored() {
        assertEquals(AppLanguage.English, AppLanguage.fromTag("en-US"))
        assertEquals(AppLanguage.English, AppLanguage.fromTag("en-GB"))
        assertEquals(AppLanguage.Turkish, AppLanguage.fromTag("tr-TR"))
    }

    @Test
    fun tagsAreCaseInsensitive() {
        assertEquals(AppLanguage.Turkish, AppLanguage.fromTag("TR"))
        assertEquals(AppLanguage.English, AppLanguage.fromTag("En-us"))
    }

    @Test
    fun missingTagFollowsTheSystemLanguage() {
        assertEquals(AppLanguage.System, AppLanguage.fromTag(null))
    }

    @Test
    fun emptyTagFollowsTheSystemLanguage() {
        assertEquals(AppLanguage.System, AppLanguage.fromTag(""))
        assertEquals(AppLanguage.System, AppLanguage.fromTag("-tr"))
    }

    @Test
    fun unsupportedLanguagesFollowTheSystemLanguage() {
        assertEquals(AppLanguage.System, AppLanguage.fromTag("de"))
        assertEquals(AppLanguage.System, AppLanguage.fromTag("fr-CA"))
        assertEquals(AppLanguage.System, AppLanguage.fromTag("zh-Hant-TW"))
    }

    @Test
    fun onlyTheExactPrimaryTagMatches() {
        assertEquals(AppLanguage.System, AppLanguage.fromTag("tra"))
        assertEquals(AppLanguage.System, AppLanguage.fromTag("english"))
    }
}
