package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.UUID

/**
 * Evidence for duplicate notification replies (UI-RESTORE UI-05 claim 2), at the Source journal.
 *
 * The Primary mints a new message ID for every send (AndroidNotificationReplyTransport.send), and the Source
 * dispatches only when the journal claim for (scope, message ID) is free (AndroidNotificationReplyTransport.handle).
 * This test counts the dispatch decisions for two attempts with separate identifiers. It does not drive the
 * Primary composable, so the lost in-flight outcome itself is not covered here.
 *
 * Observed: both attempts are allowed to dispatch. Safe behavior: a resend after an uncertain outcome reuses
 * the identifier, so the journal returns the recorded outcome instead of dispatching again.
 */
class NotificationReplyIdentifierEvidenceTest {
    @Test
    fun replyWithANewIdentifierIsDispatchedAgainAfterAnUncertainOutcome() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "notification-reply-evidence-${UUID.randomUUID()}.db"
        val firstId = uuid()
        val secondId = uuid()
        var dispatches = 0
        try {
            AndroidNotificationReplyJournal(context, name).use { journal ->
                if (journal.claim(SCOPE, firstId, "fingerprint-1") == null) {
                    dispatches++
                    journal.finish(SCOPE, firstId, NotificationReplyResult.Uncertain)
                }
            }
            AndroidNotificationReplyJournal(context, name).use { journal ->
                if (journal.claim(SCOPE, secondId, "fingerprint-2") == null) dispatches++
            }
        } finally {
            context.deleteDatabase(name)
        }
        assertEquals("dispatch decisions", 2, dispatches)
    }

    private companion object {
        const val SCOPE = "verified-link"

        fun uuid(): String = UUID.randomUUID().toString()
    }
}
