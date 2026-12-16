package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class InboxCountsTest {
    private val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
    private val x = item(InboxKind.Sms, "b", "x", at = 90)

    @Test
    fun readableRowsAreShownBesideAKindIncompleteGapThatNamesLinkKindAndCounts() {
        val page = firstPage(listOf(source("a", sms = InboxKindRead.Loaded(listOf(m1), unreadable = 2, unsaved = 1))))

        assertEquals(listOf("m1"), page.localIds())
        assertEquals(listOf(InboxGap.KindIncomplete("a", "c", InboxKind.Sms, unreadable = 2, unsaved = 1)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun incompleteKindNeverReportsEndWhilePagingAndEndsOnceTheCountClears() {
        val rows = (4 downTo 1).map { item(InboxKind.Sms, "a", "m$it", at = it * 100L) }
        val damaged = listOf(source("a", sms = InboxKindRead.Loaded(rows, unsaved = 1)))
        val shown = mutableListOf<InboxItem>()
        var cursor: InboxCursor? = null
        var page: InboxPage
        do {
            page = project(damaged, shown.toList(), InboxWindow.MoreAfter(cursor, pageSize = 2))
            assertFalse(page.isEnd, "a page with an unsaved count must not report End")
            shown += page.items
            cursor = page.cursor
        } while (page.moreAvailable)

        assertEquals(listOf("m4", "m3", "m2", "m1"), shown.map { it.key.localId })
        assertEquals(listOf(InboxGap.KindIncomplete("a", "c", InboxKind.Sms, unreadable = 0, unsaved = 1)), page.gaps)
        val cleared = listOf(source("a", sms = InboxKindRead.Loaded(rows)))
        assertTrue(project(cleared, shown, InboxWindow.UpTo(checkNotNull(cursor))).isEnd)
    }

    @Test
    fun hiddenMessagesAreAStatedStateThatPreventsEndButIsNotAFailure() {
        val page = firstPage(listOf(source("a", sms = InboxKindRead.Loaded(listOf(m1), hidden = 3))))

        assertEquals(listOf("m1"), page.localIds())
        assertEquals(listOf(InboxGap.SomeHidden("a", "c", InboxKind.Sms, hidden = 3)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun hiddenMessagesPersistAcrossPagesUntilTheCountClears() {
        val rows = (3 downTo 1).map { item(InboxKind.Sms, "a", "m$it", at = it * 100L) }
        val hidden = listOf(source("a", sms = InboxKindRead.Loaded(rows, hidden = 2)))
        val first = project(hidden, emptyList(), InboxWindow.MoreAfter(null, pageSize = 2))
        val second = project(hidden, first.items, InboxWindow.MoreAfter(first.cursor, pageSize = 2))

        assertFalse(first.isEnd)
        assertEquals(listOf("m1"), second.localIds())
        assertFalse(second.isEnd)
        assertEquals(listOf(InboxGap.SomeHidden("a", "c", InboxKind.Sms, hidden = 2)), second.gaps)
    }

    @Test
    fun loadedReadWithCountsReplacesRowsAlreadyShownInsteadOfRetainingThem() {
        val shown = firstPage(listOf(source("a", sms = loaded(m1))))

        val page =
            project(
                listOf(source("a", sms = InboxKindRead.Loaded(emptyList(), unreadable = 1))),
                shown.items,
                InboxWindow.UpTo(checkNotNull(shown.cursor)),
            )

        assertEquals(emptyList(), page.localIds())
        assertEquals(listOf(InboxGap.KindIncomplete("a", "c", InboxKind.Sms, unreadable = 1, unsaved = 0)), page.gaps)
    }

    @Test
    fun revokedLinkWithCountsIsRemovedWithoutAGap() {
        val sources =
            listOf(
                source("a", InboxScope.Revoked, sms = InboxKindRead.Loaded(listOf(m1), unreadable = 2, hidden = 1)),
                source("b", sms = loaded(x)),
            )

        val page = firstPage(sources)

        assertEquals(listOf("x"), page.localIds())
        assertTrue(page.isEnd)
    }

    @Test
    fun filterExcludingTheAffectedKindHidesItsCountsAndSelectingItShowsThem() {
        val sources = listOf(source("a", sms = InboxKindRead.Loaded(listOf(m1), unreadable = 2, hidden = 1)))

        val callsOnly = firstPage(sources, filter = InboxFilter(kinds = setOf(InboxKind.Call)))
        val smsOnly = firstPage(sources, filter = InboxFilter(kinds = setOf(InboxKind.Sms)))

        assertTrue(callsOnly.isEnd)
        assertEquals(
            listOf(
                InboxGap.KindIncomplete("a", "c", InboxKind.Sms, unreadable = 2, unsaved = 0),
                InboxGap.SomeHidden("a", "c", InboxKind.Sms, hidden = 1),
            ),
            smsOnly.gaps,
        )
    }

    @Test
    fun checkedEmptyAuthorityIsCompleteAndRemovesRowsThatAreNoLongerAuthorized() {
        val empty =
            projectInbox(InboxAuthority(emptyList()), emptyList(), InboxFilter(), InboxWindow.MoreAfter(null, 10))
        val afterRevocation =
            projectInbox(InboxAuthority(emptyList()), listOf(m1), InboxFilter(), InboxWindow.MoreAfter(null, 10))

        assertTrue(empty.isEnd)
        assertEquals(emptyList(), afterRevocation.items)
        assertTrue(afterRevocation.refreshRequired)
        assertFalse(afterRevocation.isEnd)
    }

    @Test
    fun negativeCountsAreRejected() {
        assertFailsWith<IllegalArgumentException> { InboxKindRead.Loaded(emptyList(), unsaved = -1) }
    }
}
