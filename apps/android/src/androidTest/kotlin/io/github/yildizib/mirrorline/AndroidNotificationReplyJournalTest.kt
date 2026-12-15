package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.UUID

class AndroidNotificationReplyJournalTest {
    @Test
    fun claimsAndOutcomesSurviveRestartAndRejectConflictingReplay() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "notification-reply-fixture-${UUID.randomUUID()}.db"
        try {
            AndroidNotificationReplyJournal(context, name).use { journal ->
                assertNull(journal.claim("verified-link", "reply", "fingerprint"))
            }
            AndroidNotificationReplyJournal(context, name).use { journal ->
                val status = journal.claim("verified-link", "reply", "fingerprint")
                assertEquals(NotificationReplyResult.Uncertain, status)
                assertEquals(NotificationReplyResult.Rejected, journal.claim("verified-link", "reply", "different"))
                journal.finish("verified-link", "reply", NotificationReplyResult.Dispatched)
            }
            AndroidNotificationReplyJournal(context, name).use { journal ->
                assertEquals(NotificationReplyResult.Dispatched, journal.claim("verified-link", "reply", "fingerprint"))
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
}
