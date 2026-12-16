package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class InboxLinkBindingTest {
    @Test
    fun rowsOfAnOldLinkOfTheSameSourceAreNotRetained() {
        val old = item(InboxKind.Sms, "a", "old", at = 100, challenge = "c1")
        val read = source("a", sms = InboxKindRead.Failed).copy(challengeId = "c2")

        val page = project(listOf(read), listOf(old), InboxWindow.UpTo(old.position))

        assertEquals(emptyList(), page.localIds())
        assertEquals(listOf(InboxGap.ReadFailed("a", "c2", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun oneSourceCanHaveARevokedLinkAndALiveLink() {
        val revokedLink =
            source("a", InboxScope.Revoked, sms = loaded(item(InboxKind.Sms, "a", "old", at = 100, challenge = "c1")))
                .copy(challengeId = "c1")
        val liveLink =
            source("a", sms = loaded(item(InboxKind.Sms, "a", "new", at = 90, challenge = "c2")))
                .copy(challengeId = "c2")

        val page = firstPage(listOf(revokedLink, liveLink))

        assertEquals(listOf("new"), page.localIds())
        assertTrue(page.isEnd)
    }

    @Test
    fun duplicateLinkIsRejectedWithAMessageThatNamesNoIdentifiers() {
        val error = assertFailsWith<IllegalArgumentException> { firstPage(listOf(source("a"), source("a"))) }

        assertEquals("Inbox source reads must be unique per link", error.message)
    }
}
