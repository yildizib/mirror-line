package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock

class AndroidSmsPrivacyTest {
    @Test
    fun defaultsToSenderOnlyAndReopensWithJustTheAuthorizedUnreadCount() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val database = "mirrorline-sms-privacy-test-${UUID.randomUUID()}.db"
        val protector = AndroidKeystoreBox(database)
        val primary = DeliveryDevice("account", "primary", 1, "key")
        val scope = SmsHistoryScope(primary, "challenge", "source")
        val foreign = scope.copy(local = primary.copy(accountId = "other"))
        val scopes = listOf(scope)
        val event = SmsEvent(SmsEvent.VERSION, testSim, SENDER, SmsDirection.Incoming, Clock.System.now(), BODY)
        try {
            AndroidSmsInbox(context, protector, database).use { inbox ->
                assertTrue(inbox.commit(scope.storageKey, "read", "1", event))
                inbox.markRead(scopes, inbox.page(scopes).conversations.single())
                assertTrue(inbox.commit(scope.storageKey, "unread", "2", event))
                assertTrue(inbox.commit(scope.storageKey, "sent", "3", event.copy(direction = SmsDirection.Outgoing)))
                assertTrue(inbox.commit(foreign.storageKey, "foreign", "4", event))
                val default = inbox.page(scopes)
                assertEquals(SmsPrivacy.SenderOnly, default.privacy)
                assertEquals(SENDER, default.conversations.single().peerAddress)
                assertNull(default.conversations.single().preview)
                inbox.setPrivacy(SmsPrivacy.SenderAndContent)
                val withPreview = inbox.page(scopes).conversations.single()
                assertEquals(BODY, withPreview.preview)
                inbox.setPrivacy(SmsPrivacy.NewSmsOnly)
            }
            AndroidSmsInbox(context, protector, database).use { reopened ->
                val summary = reopened.page(scopes, "no matching query")
                assertEquals(SmsPrivacy.NewSmsOnly, summary.privacy)
                assertTrue(summary.conversations.isEmpty())
                assertEquals(1, summary.newSmsCount)
            }
        } finally {
            context.deleteDatabase(database)
            context.deleteSharedPreferences("$database-settings")
            protector.clear()
        }
    }
}

private val testSim = SmsSim(0, "00000000-0000-0000-0000-000000000001")
private const val SENDER = "+12025550101"
private const val BODY = "Private message text"
