package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Instant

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

    @Test
    fun identifiersAreRedactedInEveryPrintedInboxType() {
        val key = InboxKey(InboxKind.Sms, "SRC-SECRET-1", "CHAL-SECRET-2", "LOCAL-SECRET-3")
        val row = InboxItem(key, Instant.fromEpochSeconds(100), 1, "title", "preview", InboxOpenRef("token"))
        val read =
            InboxSourceRead(
                "SRC-SECRET-1",
                "CHAL-SECRET-2",
                InboxScope.Verified,
                mapOf(InboxKind.Sms to InboxKindRead.Loaded(listOf(row), unreadable = 1)),
            )
        val page = firstPage(listOf(read))
        val gaps =
            listOf(
                InboxGap.UnverifiedSource("SRC-SECRET-1", "CHAL-SECRET-2"),
                InboxGap.ReadFailed("SRC-SECRET-1", "CHAL-SECRET-2", InboxKind.Sms),
                InboxGap.KindIncomplete("SRC-SECRET-1", "CHAL-SECRET-2", InboxKind.Sms, unreadable = 1, unsaved = 0),
                InboxGap.SomeHidden("SRC-SECRET-1", "CHAL-SECRET-2", InboxKind.Sms, hidden = 2),
                InboxGap.ReadIncomplete("SRC-SECRET-1", "CHAL-SECRET-2", InboxKind.Sms),
            )
        val printed =
            listOf(
                key.toString(),
                row.position.toString(),
                read.toString(),
                InboxAuthority(listOf(read)).toString(),
                InboxFilter(sourceIds = setOf("SRC-SECRET-1")).toString(),
                page.toString(),
            ) + gaps.map { it.toString() }

        listOf("SRC-SECRET-1", "CHAL-SECRET-2", "LOCAL-SECRET-3").forEach { secret ->
            assertFalse(printed.any { it.contains(secret) }, "printed Inbox text exposed an identifier")
        }
    }
}
