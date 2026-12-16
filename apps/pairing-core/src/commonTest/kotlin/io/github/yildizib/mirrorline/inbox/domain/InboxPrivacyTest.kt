package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class InboxPrivacyTest {
    @Test
    fun rowRevokedAfterFirstPageIsSignalledAsRefreshAndNeverAppended() {
        val x = item(InboxKind.Sms, "b", "x", at = 300)
        val secret = item(InboxKind.Sms, "a", "secret", at = 200)
        val y = item(InboxKind.Sms, "b", "y", at = 100)
        val z = item(InboxKind.Sms, "b", "z", at = 50)
        val shown = firstPage(listOf(source("a", sms = loaded(secret)), source("b", sms = loaded(x, y))), pageSize = 3)

        val later =
            listOf(
                source("a", InboxScope.Revoked, sms = loaded(secret)),
                source("b", sms = loaded(x, y, z)),
            )
        val more = project(later, shown.items, InboxWindow.MoreAfter(shown.cursor, 3))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertFalse(more.isEnd)
    }

    @Test
    fun itemOpenRefAndSourceReadStringsDoNotExposeTitlePreviewOrToken() {
        val secret =
            item(InboxKind.Sms, "a", "m1", at = 100).copy(
                title = "SECRET-TITLE",
                preview = "SECRET-PREVIEW",
                openRef = InboxOpenRef("SECRET-TOKEN"),
            )
        val read = source("a", sms = loaded(secret))
        val printed =
            listOf(
                secret.toString(),
                secret.openRef.toString(),
                read.toString(),
                firstPage(listOf(read)).toString(),
            )

        listOf("SECRET-TITLE", "SECRET-PREVIEW", "SECRET-TOKEN").forEach { value ->
            assertFalse(printed.any { it.contains(value) }, "printed Inbox text exposed a secret value")
        }
    }
}
