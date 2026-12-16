package io.github.yildizib.mirrorline

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Test

/**
 * The keyboard actions of real forms. Next moves focus to the following field; Done on the last field submits.
 * Assumes the device language is English and no local account server is running on the device.
 */
class FormKeyboardTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    @Test
    fun signInMovesFromEmailToPasswordWithNextAndSubmitsFromPasswordWithDone() {
        launch(localAccounts = true) {
            compose.onNode(hasText("Sign in") and hasClickAction()).performClick()
            val email = compose.onNode(hasSetTextAction() and hasContentDescription("Email"))
            email.performClick().assertIsFocused()

            email.performImeAction()

            compose.onNode(hasSetTextAction() and hasContentDescription("Password")).assertIsFocused()
            compose.onNode(hasSetTextAction() and hasContentDescription("Password")).performImeAction()
            compose.onNodeWithText("Enter an email address and a password.").assertIsDisplayed()
        }
    }

    @Test
    fun registrationMovesFromEmailToPasswordWithNextAndSubmitsFromPasswordWithDone() {
        launch(localAccounts = false) {
            compose.onNode(hasText("Create account") and hasClickAction()).performClick()
            val email = compose.onNode(hasSetTextAction() and hasContentDescription("Email"))
            email.performClick().assertIsFocused()

            email.performImeAction()

            compose.onNode(hasSetTextAction() and hasContentDescription("Password")).assertIsFocused()
            compose.onNode(hasSetTextAction() and hasContentDescription("Password")).performImeAction()
            compose.onNodeWithText("Enter an email address and a password.").assertIsDisplayed()
        }
    }

    @Test
    fun singleFieldSecurityFormSubmitsFromItsOnlyFieldWithDone() {
        launch(localAccounts = true) {
            compose.onNode(hasText("Reset password") and hasClickAction()).performClick()
            val email = compose.onNode(hasSetTextAction() and hasContentDescription("Account email"))
            email.performClick().performTextInput("person@example.test")

            email.performImeAction()

            // Done submitted if the form shows progress, moves to the code step, or reports an error.
            val reported = SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion)
            val submitted = hasProgress or hasText("Current email code") or reported
            compose.waitUntil(15_000) { compose.onAllNodes(submitted).fetchSemanticsNodes().isNotEmpty() }
        }
    }

    private fun launch(
        localAccounts: Boolean,
        body: () -> Unit,
    ) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent(context, MainActivity::class.java).putExtra("local_registration", localAccounts)
        ActivityScenario.launch<MainActivity>(intent).use { body() }
    }
}
