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
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import java.io.IOException

private const val EMAIL = "reset.user@example.test"
private const val CODE = "123456"
private const val PASSWORD = "Abc-1234"
private const val RESET_CODE = "/accounts/security/reset-password/code"
private const val RESET_CONFIRM = "/accounts/security/reset-password/confirm"
private const val DELETE_CODE = "/accounts/security/delete/code"
private const val DELETE_CONFIRM = "/accounts/security/delete/confirm"
private const val SESSION = "/accounts/session"
private const val RATE_LIMITED = "Too many requests. Wait before trying again."
private const val COMPLETED = "Account security operation completed."

/**
 * Account deletion and password reset end or revoke access, so the keyboard's Done only closes the keyboard on a
 * complete form and the explicit button sends the request. Each test runs the real screens and the real adapters
 * against [FakeAccountServer] and compares the exact requests it recorded. Assumes the device language is English.
 */
class SecurityRevokingFormsTest {
    @get:Rule
    val compose = createEmptyComposeRule()
    private val device = LiveAccountDevice(compose)

    @Test
    fun resetPasswordAddressDoneClosesTheKeyboardAndTheButtonSendsOneCodeRequest() {
        device.server.script(RESET_CODE, FakeReply(202))
        device.launch().use {
            device.awaitText("Reset password")
            device.button("Reset password").performClick()
            device.type("Account email", EMAIL)

            device.field("Account email").performImeAction()

            device.field("Account email").assertIsNotFocused()
            device.assertNoRequestState()
            assertEquals(emptyList<String>(), device.requestLines)
            device.button("Send verification code").performClick()
            device.awaitText("Current email code")
            assertEquals(listOf("POST $RESET_CODE"), device.requestLines)
            val code = device.server.requests.single()
            assertEquals("""{"email":"$EMAIL"}""", code.body)
            assertNull(code.authorization)
        }
    }

    @Test
    fun resetPasswordCodeStepDoneClosesTheKeyboardAndTheButtonSendsOneConfirmRequest() {
        device.server.script(RESET_CODE, FakeReply(202))
        device.server.script(RESET_CONFIRM, FakeReply(204))
        device.launch().use {
            device.awaitText("Reset password")
            device.button("Reset password").performClick()
            device.type("Account email", EMAIL)
            device.button("Send verification code").performClick()
            device.awaitText("Current email code")
            device.type("Current email code", CODE)

            device.field("Current email code").performImeAction()

            device.field("New password").assertIsFocused()
            device.fillAndPressKeyboardAction("New password", PASSWORD)
            device.field("New password").assertIsNotFocused()
            compose.waitForIdle()
            assertEquals(listOf("POST $RESET_CODE"), device.requestLines)
            device.button("Confirm").performClick()
            device.awaitText(COMPLETED)
            assertEquals(listOf("POST $RESET_CODE", "POST $RESET_CONFIRM"), device.requestLines)
            val confirm = device.server.requests.last()
            assertEquals("""{"email":"$EMAIL","newPassword":"$PASSWORD","currentAddressCode":"$CODE"}""", confirm.body)
            assertNull(confirm.authorization)
        }
    }

    @Test
    fun deleteAccountAddressDoneClosesTheKeyboardAndTheButtonSendsOneCodeRequest() {
        signedIn()
        device.server.script(DELETE_CODE, FakeReply(202))
        device.launch().use {
            device.awaitText("Your devices")
            device.button("Delete account").performClick()
            device.type("Account email", EMAIL)

            device.field("Account email").performImeAction()

            device.field("Account email").assertIsNotFocused()
            device.assertNoRequestState()
            assertEquals(listOf("GET $SESSION"), device.requestLines)
            device.button("Send verification code").performClick()
            device.awaitText("Current email code")
            assertEquals(listOf("GET $SESSION", "POST $DELETE_CODE"), device.requestLines)
            val code = device.server.requests.last()
            assertEquals("""{"email":"$EMAIL"}""", code.body)
            assertEquals("Bearer access-1", code.authorization)
        }
    }

    @Test
    fun deleteAccountCodeStepDoneClosesTheKeyboardAndTheButtonSendsOneConfirmRequest() {
        signedIn()
        device.server.script(DELETE_CODE, FakeReply(202))
        device.server.script(DELETE_CONFIRM, FakeReply(204))
        device.launch().use {
            device.awaitText("Your devices")
            device.button("Delete account").performClick()
            device.type("Account email", EMAIL)
            device.button("Send verification code").performClick()
            device.awaitText("Current email code")
            device.type("Current email code", CODE)

            device.field("Current email code").performImeAction()

            device.field("Current password").assertIsFocused()
            device.fillAndPressKeyboardAction("Current password", PASSWORD)
            device.field("Current password").assertIsNotFocused()
            compose.waitForIdle()
            assertEquals(listOf("GET $SESSION", "POST $DELETE_CODE"), device.requestLines)
            device.button("Confirm").performClick()
            device.awaitText(COMPLETED)
            assertEquals(listOf("GET $SESSION", "POST $DELETE_CODE", "POST $DELETE_CONFIRM"), device.requestLines)
            val confirm = device.server.requests.last()
            val body = """{"email":"$EMAIL","currentPassword":"$PASSWORD","currentAddressCode":"$CODE"}"""
            assertEquals(body, confirm.body)
            assertEquals("Bearer access-1", confirm.authorization)
        }
    }

    @Test
    fun aRateLimitedAndAnUnavailableServerShowTheirMessagesAndKeepTheEmail() {
        device.server.script(
            RESET_CODE,
            FakeReply(429),
            FakeReply(failure = IOException("synthetic connection failure")),
            FakeReply(202),
        )
        device.launch().use {
            device.awaitText("Reset password")
            device.button("Reset password").performClick()
            device.type("Account email", EMAIL)

            device.button("Send verification code").performClick()
            device.awaitAnswerToRequest(1)

            device.awaitText(RATE_LIMITED)
            device.field("Account email").assert(displays(EMAIL))
            device.button("Send verification code").performClick()
            device.awaitAnswerToRequest(2)
            device.awaitText("The service is unavailable. Please try again.")
            assertEquals(0, compose.onAllNodes(hasText(RATE_LIMITED)).fetchSemanticsNodes().size)
            device.field("Account email").assert(displays(EMAIL))
            device.button("Send verification code").performClick()
            device.awaitText("Current email code")
            assertEquals(List(3) { "POST $RESET_CODE" }, device.requestLines)
            // The failed connection never accepts the body, so the fake records nothing for the second request.
            val sent = """{"email":"$EMAIL"}"""
            assertEquals(listOf(sent, "", sent), device.server.requests.map { it.body })
        }
    }

    private fun signedIn() {
        device.sessions.session = PrimarySession("access-1", "refresh-1")
        device.server.script(SESSION, FakeReply(204))
    }
}
