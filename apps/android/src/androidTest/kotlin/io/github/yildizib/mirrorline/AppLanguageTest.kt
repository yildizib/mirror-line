package io.github.yildizib.mirrorline

import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.localization.AppLanguage
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import java.time.ZoneOffset
import java.util.Locale
import kotlin.time.Instant

/** Assumes the device language is English. */
class AppLanguageTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @After
    fun restoreSystemLanguage() {
        compose.activityRule.scenario.onActivity { activity ->
            val settings = AndroidLanguageSettings(activity)
            if (settings.selected != AppLanguage.System) settings.select(AppLanguage.System)
        }
    }

    @Test
    fun selectedLanguageSurvivesRecreationAndKeepsTheCurrentScreen() {
        click("Create account")
        expect("Email")

        chooseLanguage("Language: System language", "Türkçe")
        expect("E-posta")
        assertSelected(AppLanguage.Turkish)

        compose.activityRule.scenario.recreate()
        expect("E-posta")
        assertSelected(AppLanguage.Turkish)

        chooseLanguage("Dil: Türkçe", "English")
        expect("Email")

        chooseLanguage("Language: English", "System language")
        expect("Email")
        assertSelected(AppLanguage.System)
    }

    @Test
    fun changingLanguageKeepsTheStoredSession() =
        runBlocking {
            val store = AndroidSessionStore(InstrumentationRegistry.getInstrumentation().targetContext)
            assumeTrue("Never overwrite a session that already exists on the device.", store.read() == null)
            val session = PrimarySession("synthetic-access", "synthetic-refresh")
            store.write(session)
            try {
                chooseLanguage("Language: System language", "Türkçe")
                expect("Hoş geldiniz")
                assertEquals(session.refreshToken, store.read()?.refreshToken)
                assertEquals(session.accessToken, store.read()?.accessToken)
            } finally {
                store.clear()
            }
        }

    @Test
    fun formatsFollowTheGivenLocale() {
        val at = Instant.parse("2026-03-05T14:07:00Z")
        val turkish = AndroidLocaleFormats({ Locale.forLanguageTag("tr-TR") }, { ZoneOffset.UTC })
        val english = AndroidLocaleFormats({ Locale.US }, { ZoneOffset.UTC })

        assertEquals("%50", turkish.percent(50))
        assertEquals("50%", english.percent(50))
        assertEquals(true, turkish.timestamp(at).startsWith("5 Mar 2026"))
        assertEquals(true, english.timestamp(at).startsWith("Mar 5, 2026"))
    }

    private fun chooseLanguage(
        menu: String,
        option: String,
    ) {
        compose.onNode(hasContentDescription(menu)).performScrollTo().performClick()
        compose.onNode(hasText(option) and hasClickAction()).performClick()
    }

    private fun assertSelected(expected: AppLanguage) {
        compose.activityRule.scenario.onActivity { activity ->
            assertEquals(expected, AndroidLanguageSettings(activity).selected)
        }
    }

    private fun click(label: String) {
        compose.onNode(hasText(label) and hasClickAction()).performScrollTo().performClick()
    }

    private fun expect(text: String) {
        compose.waitUntil(timeoutMillis = 10_000) {
            compose.onAllNodes(hasText(text)).fetchSemanticsNodes().isNotEmpty()
        }
    }
}
