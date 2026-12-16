package io.github.yildizib.mirrorline

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/**
 * The keyboard actions of real forms. Next moves focus to the following field; Done on the last field submits a
 * complete form and always closes the keyboard. No test here sends a request to a server.
 * Assumes the device language is English.
 */
class FormKeyboardTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    @Test
    fun signInMovesFromEmailToPasswordWithNextAndDoneWithoutAFillInFormClosesTheKeyboard() {
        launch(localAccounts = true) {
            compose.onNode(hasText("Sign in") and hasClickAction()).performClick()
            val email = compose.onNode(hasSetTextAction() and hasText("Email"))
            email.performClick().assertIsFocused()

            email.performImeAction()

            val password = compose.onNode(hasSetTextAction() and hasText("Password"))
            password.assertIsFocused()
            password.performImeAction()
            compose.onNodeWithText("Enter an email address and a password.").assertIsDisplayed()
            password.assertIsNotFocused()
        }
    }

    @Test
    fun registrationMovesFromEmailToPasswordWithNextAndDoneWithoutAFillInFormClosesTheKeyboard() {
        launch(localAccounts = false) {
            compose.onNode(hasText("Create account") and hasClickAction()).performClick()
            val email = compose.onNode(hasSetTextAction() and hasText("Email"))
            email.performClick().assertIsFocused()

            email.performImeAction()

            val password = compose.onNode(hasSetTextAction() and hasText("Password"))
            password.assertIsFocused()
            password.performImeAction()
            compose.onNodeWithText("Enter an email address and a password.").assertIsDisplayed()
            password.assertIsNotFocused()
        }
    }

    @Test
    fun singleFieldSecurityFormDoneOnAnIncompleteFormClosesTheKeyboardAndSendsNothing() {
        launch(localAccounts = true) {
            compose.onNode(hasText("Reset password") and hasClickAction()).performClick()
            assertNoRequestState()
            val email = compose.onNode(hasSetTextAction() and hasText("Account email"))
            email.performClick().assertIsFocused()

            email.performImeAction()

            email.assertIsNotFocused()
            assertNoRequestState()
        }
    }

    /** Progress, the code step and an error are all absent: no request is in flight or has been answered. */
    private fun assertNoRequestState() {
        assertEquals(0, compose.onAllNodes(hasProgress).fetchSemanticsNodes().size)
        assertEquals(0, compose.onAllNodes(hasText("Current email code")).fetchSemanticsNodes().size)
        assertEquals(
            0,
            compose
                .onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion))
                .fetchSemanticsNodes()
                .size,
        )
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
