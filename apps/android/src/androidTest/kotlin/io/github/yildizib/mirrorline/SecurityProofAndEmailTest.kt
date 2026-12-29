package io.github.yildizib.mirrorline

import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

private const val OLD_EMAIL = "old.user@example.test"
private const val NEW_EMAIL = "new.user@example.test"
private const val CODE = "123456"
private const val NEW_CODE = "654321"
private const val PASSWORD = "Abc-1234"
private const val SESSION = "/accounts/session"
private const val EMAIL_CODE = "/accounts/security/change-email/code"
private const val EMAIL_CONFIRM = "/accounts/security/change-email/confirm"
private const val REJECTED = "Could not confirm the operation. Check the details and codes."
private const val BEARER = "Bearer access-1"

/**
 * Change email: Next moves focus, Done follows the form state, and a rejected proof keeps what was typed. Change
 * email neither ends the account nor revokes its authority, so unlike deletion and reset its keyboard Done submits
 * a complete form. The real screens and adapters run against [FakeAccountServer]. Assumes an English device.
 */
class SecurityProofAndEmailTest {
    @get:Rule
    val compose = createEmptyComposeRule()
    private val device = LiveAccountDevice(compose)

    @Test
    fun changeEmailNextMovesFocusAndDoneSubmitsOnlyACompleteForm() {
        signedIn()
        device.server.script(EMAIL_CODE, FakeReply(202))
        device.launch().use {
            device.awaitText("Your devices")
            device.button("Change email").performClick()
            device.type("Account email", OLD_EMAIL)

            device.field("Account email").performImeAction()

            device.field("New email").assertIsFocused()
            device.field("New email").performImeAction()
            device.field("New email").assertIsNotFocused()
            device.assertNoRequestState()
            assertEquals(listOf("GET $SESSION"), device.requestLines)
            device.fillAndPressKeyboardAction("New email", NEW_EMAIL)
            device.awaitText("Current email code")
            assertEquals(listOf("GET $SESSION", "POST $EMAIL_CODE"), device.requestLines)
            val code = device.server.requests.last()
            assertEquals("""{"email":"$OLD_EMAIL","newEmail":"$NEW_EMAIL"}""", code.body)
            assertEquals(BEARER, code.authorization)
        }
    }

    @Test
    fun aRejectedThenExpiredProofShowsItsErrorAndKeepsTheEnteredProof() {
        signedIn()
        device.server.script(EMAIL_CODE, FakeReply(202))
        device.server.script(EMAIL_CONFIRM, FakeReply(400), FakeReply(401), FakeReply(204))
        device.launch().use {
            device.awaitText("Your devices")
            device.button("Change email").performClick()
            device.type("Account email", OLD_EMAIL)
            device.type("New email", NEW_EMAIL)
            device.button("Send verification code").performClick()
            device.awaitText("Current email code")
            device.type("Current email code", CODE)
            device.field("Current email code").performImeAction()
            device.field("New email code").assertIsFocused()
            device.fillAndPressKeyboardAction("New email code", NEW_CODE)
            device.field("Current password").assertIsFocused()
            device.type("Current password", PASSWORD)
            device.field("Current password").performImeAction()
            device.awaitAnswerToRequest(3)
            device.awaitText(REJECTED)
            assertProofKept()

            device.button("Confirm").performClick()
            device.awaitAnswerToRequest(4)
            device.awaitText(REJECTED)
            assertProofKept()
            device.button("Confirm").performClick()
            device.awaitText("Account security operation completed.")

            val confirms = device.server.requests.filter { it.path == EMAIL_CONFIRM }
            val body =
                """{"email":"$OLD_EMAIL","newEmail":"$NEW_EMAIL","currentPassword":"$PASSWORD",""" +
                    """"currentAddressCode":"$CODE","newAddressCode":"$NEW_CODE"}"""
            assertEquals(List(3) { body }, confirms.map { it.body })
            assertEquals(List(3) { BEARER }, confirms.map { it.authorization })
            assertEquals(5, device.server.requests.size)
        }
    }

    /** What was typed is still in the fields and the form is still the proof step. */
    private fun assertProofKept() {
        device.field("Current email code").assert(displays(CODE))
        device.field("New email code").assert(displays(NEW_CODE))
        device.field("Current password").assert(displays("•".repeat(PASSWORD.length)))
        assertEquals(1, compose.onAllNodes(hasText("Confirm")).fetchSemanticsNodes().size)
    }

    private fun signedIn() {
        device.sessions.session = PrimarySession("access-1", "refresh-1")
        device.server.script(SESSION, FakeReply(204))
    }
}
