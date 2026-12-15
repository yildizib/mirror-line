package io.github.yildizib.mirrorline

import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.presentation.SmsConversationList
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.smsConversations
import org.junit.Rule
import org.junit.Test
import java.util.UUID
import kotlin.time.Instant

class PrimarySmsConversationTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun filtersProtectedHistoryBySourceAndSimWithoutDisplayingBodies() {
        val conversations = protectedConversations()
        compose.runOnUiThread {
            compose.activity.setContent { MaterialTheme { Column { SmsConversationList(conversations) } } }
        }
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(3)
        compose.onNodeWithText(BODY).assertDoesNotExist()
        compose.onNodeWithText(OTHER_ACCOUNT_SENDER).assertDoesNotExist()

        select("Source filter: All", "source-a")
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(2)
        compose.onNodeWithText("+12025550103").assertDoesNotExist()
        select("SIM filter: All", "SIM slot 2 · 00000002")
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(1)
        compose.onNodeWithText("+12025550102").assertIsDisplayed()
        compose.onNodeWithText(BODY).assertDoesNotExist()

        select("Source filter: source-a", "source-b")
        compose.onNodeWithText("No SMS conversations match.").assertIsDisplayed()
        select("SIM filter: SIM slot 2 · 00000002", "All")
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(1)
        compose.onNodeWithText("+12025550103").assertIsDisplayed()
    }

    private fun select(
        filter: String,
        option: String,
    ) {
        compose.onNodeWithText(filter).performClick()
        compose.onNodeWithText(option).performClick()
    }

    private fun protectedConversations(): List<SmsConversation> {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "mirrorline-sms-conversations-test-${UUID.randomUUID()}"
        val protector = AndroidKeystoreBox(name)
        val primary = DeliveryDevice("account", "primary", 1, "key")
        val sourceA = SmsHistoryScope(primary, "challenge-a", "source-a")
        val sourceB = SmsHistoryScope(primary, "challenge-b", "source-b")
        val other = sourceA.copy(local = primary.copy(accountId = "other"))
        val first = SmsSim(0, "00000000-0000-0000-0000-000000000001")
        val second = SmsSim(1, "00000000-0000-0000-0000-000000000002")
        try {
            AndroidSmsInbox(context, protector, "$name.db").use { inbox ->
                val time = Instant.fromEpochSeconds(10)
                val event = SmsEvent(SmsEvent.VERSION, first, "+12025550101", SmsDirection.Incoming, time, BODY)
                inbox.commit(sourceA.storageKey, "1", "fp1", event)
                inbox.commit(sourceA.storageKey, "2", "fp2", event.copy(sim = second, peerAddress = "+12025550102"))
                inbox.commit(sourceB.storageKey, "3", "fp3", event.copy(peerAddress = "+12025550103"))
                inbox.commit(other.storageKey, "4", "fp4", event.copy(peerAddress = OTHER_ACCOUNT_SENDER))
            }
            return AndroidSmsInbox(context, protector, "$name.db").use { inbox ->
                smsConversations(listOf(sourceA, sourceB).flatMap(inbox::history))
            }
        } finally {
            context.deleteDatabase("$name.db")
            protector.clear()
        }
    }
}

private const val BODY = "Protected message content"
private const val OTHER_ACCOUNT_SENDER = "+12025550104"
