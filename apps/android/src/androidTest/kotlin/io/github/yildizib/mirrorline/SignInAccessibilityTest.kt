package io.github.yildizib.mirrorline

import android.content.Intent
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Test

class SignInAccessibilityTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    @Test
    fun signInFieldsHaveLabelsAndValidationCanBeAnnounced() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val openLocalSignIn = Intent(context, MainActivity::class.java).putExtra("local_registration", true)
        ActivityScenario.launch<MainActivity>(openLocalSignIn).use {
            val signIn = hasText("Sign in") and hasClickAction()
            compose.onNode(signIn).performClick()
            // The label sits above the field, so the field names itself through its content description.
            compose.onNode(hasContentDescription("Email") and hasSetTextAction()).assertIsDisplayed()
            compose.onNode(hasContentDescription("Password") and hasSetTextAction()).assertIsDisplayed()
            compose.onNode(signIn).performClick()
            compose
                .onNodeWithText("Enter an email address and a password.")
                .assertIsDisplayed()
                .assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite))
        }
    }
}
