package io.github.yildizib.mirrorline

import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.presentation.SmsConversationList
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Rule
import org.junit.Test
import java.util.UUID
import kotlin.time.Instant

class PrimarySmsConversationTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "mirrorline-sms-conversations-test-${UUID.randomUUID()}"
    private val protector = AndroidKeystoreBox(name)
    private val primary = DeliveryDevice("account", "primary", 1, "key")
    private val sourceA = SmsHistoryScope(primary, "challenge-a", "source-a")
    private val sourceB = SmsHistoryScope(primary, "challenge-b", "source-b")

    @After
    fun clearFixture() {
        context.deleteDatabase("$name.db")
        protector.clear()
    }

    @Test
    fun filtersProtectedHistoryBySourceAndSimWithoutDisplayingBodies() {
        mountHistory()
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

    @Test
    fun searchesProtectedHistoryWithinSourceSimAndAccountWithoutShowingBody() {
        mountHistory()
        select("Source filter: All", "source-a")
        select("SIM filter: All", "SIM slot 2 · 00000002")
        search("protected MESSAGE", "+12025550102")
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(1)
        compose.onNodeWithText(BODY).assertDoesNotExist()
        select("Source filter: source-a", "source-b")
        compose.onNodeWithText("No SMS conversations match.").assertExists()
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(0)
        select("SIM filter: SIM slot 2 · 00000002", "All")
        select("Source filter: source-b", "All")
        search("another account only", "No SMS conversations match.")
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(0)
        search("5550103", "+12025550103")
        compose.onAllNodesWithTag("sms-sender").assertCountEquals(1)
    }

    private fun search(
        query: String,
        expected: String,
    ) {
        compose.onNode(hasSetTextAction()).performTextReplacement(query)
        compose.waitUntil(timeoutMillis = 5_000) {
            compose.onAllNodes(hasText(expected)).fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun select(
        filter: String,
        option: String,
    ) {
        compose.onNodeWithText(filter).performClick()
        compose.onNodeWithText(option).performClick()
    }

    private fun mountHistory() {
        val other = sourceA.copy(local = primary.copy(accountId = "other"))
        val first = SmsSim(0, "00000000-0000-0000-0000-000000000001")
        val second = SmsSim(1, "00000000-0000-0000-0000-000000000002")
        AndroidSmsInbox(context, protector, "$name.db").use { inbox ->
            val time = Instant.fromEpochSeconds(10)
            val event = SmsEvent(SmsEvent.VERSION, first, "+12025550101", SmsDirection.Incoming, time, BODY)
            inbox.commit(sourceA.storageKey, "1", "fp1", event)
            inbox.commit(sourceA.storageKey, "2", "fp2", event.copy(sim = second, peerAddress = "+12025550102"))
            inbox.commit(sourceB.storageKey, "3", "fp3", event.copy(peerAddress = "+12025550103"))
            val foreign = event.copy(peerAddress = OTHER_ACCOUNT_SENDER, body = "$BODY another account only")
            inbox.commit(other.storageKey, "4", "fp4", foreign)
        }
        val conversations = protectedConversations("")
        compose.runOnUiThread {
            compose.activity.setContent {
                MaterialTheme {
                    Column {
                        SmsConversationList(conversations) { query ->
                            withContext(Dispatchers.IO) { protectedConversations(query) }
                        }
                    }
                }
            }
        }
    }

    private fun protectedConversations(query: String): List<SmsConversation> =
        AndroidSmsInbox(context, protector, "$name.db").use { it.conversations(listOf(sourceA, sourceB), query) }
}

private const val BODY = "Protected message content"
private const val OTHER_ACCOUNT_SENDER = "+12025550104"
