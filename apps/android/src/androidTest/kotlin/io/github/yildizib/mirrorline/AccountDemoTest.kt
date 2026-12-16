package io.github.yildizib.mirrorline

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import org.junit.Rule
import org.junit.Test

class AccountDemoTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun registrationVerificationRetryAndFirstSignInReachUnpairedHome() {
        compose.onNodeWithText("Demo · Test data only").assertIsDisplayed()
        click("Create account")
        click("Create account")
        expect("Enter an email address and a password.")

        enterDemoCredentials()
        click("Try again")
        expect("Verify your email")

        enter("Verification code", "999999")
        click("Verify email")
        expect("That code does not match. Try again.")
        enter("Verification code", "012345")
        click("Try again")

        expect("Try demo@example.test with password Demo-1234.")
        enterDemoCredentials()
        click("Sign in")
        expect("No devices paired yet.")
        click("End demo")
        expect("Welcome")
    }

    private fun enterDemoCredentials() {
        enter("Email", "demo@example.test")
        enter("Password", "Demo-1234")
    }

    private fun enter(
        label: String,
        value: String,
    ) {
        compose
            .onNode(hasSetTextAction() and hasContentDescription(label))
            .performScrollTo()
            .performTextReplacement(value)
    }

    private fun click(label: String) {
        compose
            .onNode(hasText(label) and hasClickAction())
            .performScrollTo()
            .performClick()
    }

    private fun expect(text: String) {
        compose.waitUntil(timeoutMillis = 5_000) {
            compose.onAllNodes(hasText(text)).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithText(text).performScrollTo().assertIsDisplayed()
    }
}
