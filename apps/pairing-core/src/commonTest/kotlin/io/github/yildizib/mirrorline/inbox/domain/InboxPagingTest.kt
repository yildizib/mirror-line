package io.github.yildizib.mirrorline.inbox.domain

import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Instant

class InboxPagingTest {
    @Test
    fun revisedItemThatMovesAboveUnseenCursorIsShownOnceByRefresh() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 2)
        val boundary = checkNotNull(shown.cursor)
        val revisedM1 = m1.copy(revision = 2, reportedAt = Instant.fromEpochSeconds(400))
        val snapshot = listOf(source("a", sms = loaded(m3, m2, revisedM1)))

        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(boundary))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(boundary, pageSize = 2))

        assertEquals(listOf("m1", "m3", "m2"), refreshed.localIds())
        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertFalse(more.isEnd)
    }

    @Test
    fun revisedItemAlreadyShownIsNotDuplicatedAfterMovingUp() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 3)
        val boundary = checkNotNull(shown.cursor)
        val revisedM2 = m2.copy(revision = 2, reportedAt = Instant.fromEpochSeconds(400))
        val snapshot = listOf(source("a", sms = loaded(m3, revisedM2, m1)))

        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(boundary))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(boundary, pageSize = 2))

        assertEquals(listOf("m2", "m3", "m1"), refreshed.localIds())
        assertEquals(emptyList(), more.items)
        assertFalse(more.refreshRequired)
        assertTrue(more.isEnd)
    }

    @Test
    fun lateEventInsideTheWindowAppearsInPlaceOnRefreshOnly() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val boundary = checkNotNull(shown.cursor)
        val late = item(InboxKind.Sms, "a", "late", at = 250)
        val snapshot = listOf(source("a", sms = loaded(m3, late, m2)))

        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(boundary))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(boundary, pageSize = 2))

        assertEquals(listOf("m3", "late", "m2"), refreshed.localIds())
        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertFalse(more.isEnd)
    }

    @Test
    fun lateEventBelowTheWindowAppearsOnALaterPage() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val late = item(InboxKind.Sms, "a", "late", at = 50)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 2)
        val boundary = checkNotNull(shown.cursor)
        val snapshot = listOf(source("a", sms = loaded(m3, m2, m1, late)))

        val secondPage = project(snapshot, shown.items, InboxWindow.MoreAfter(boundary, pageSize = 2))
        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(boundary))

        assertEquals(listOf("m1", "late"), secondPage.localIds())
        assertTrue(secondPage.isEnd)
        assertEquals(listOf("m3", "m2"), refreshed.localIds())
    }

    @Test
    fun removedBoundaryItemStillPagesFromItsPosition() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 2)
        val boundary = checkNotNull(shown.cursor)
        val snapshot = listOf(source("a", sms = loaded(m3, m1)))

        val secondPage = project(snapshot, shown.items, InboxWindow.MoreAfter(boundary, pageSize = 2))
        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(boundary))

        assertEquals(listOf("m1"), secondPage.localIds())
        assertTrue(secondPage.isEnd)
        assertEquals(listOf("m3"), refreshed.localIds())
    }

    @Test
    fun filterSelectsBeforeSlicingSoOtherKindsDoNotUsePageSlots() {
        val sources =
            listOf(
                source(
                    "a",
                    sms =
                        loaded(
                            item(InboxKind.Sms, "a", "s1", at = 200),
                            item(InboxKind.Sms, "a", "s2", at = 190),
                        ),
                    calls =
                        loaded(
                            item(InboxKind.Call, "a", "c1", at = 300),
                            item(InboxKind.Call, "a", "c2", at = 280),
                            item(InboxKind.Call, "a", "c3", at = 210),
                        ),
                ),
            )
        val smsOnly = InboxFilter(kinds = setOf(InboxKind.Sms))

        val firstSms = project(sources, emptyList(), InboxWindow.MoreAfter(null, pageSize = 1), smsOnly)
        val secondSms = project(sources, firstSms.items, InboxWindow.MoreAfter(firstSms.cursor, pageSize = 1), smsOnly)

        assertEquals(listOf("s1"), firstSms.localIds())
        assertTrue(firstSms.moreAvailable)
        assertEquals(listOf("s2"), secondSms.localIds())
        assertFalse(secondSms.moreAvailable)
        assertTrue(secondSms.isEnd)
    }

    @Test
    fun pageSizeMustBePositive() {
        assertFailsWith<IllegalArgumentException> { InboxWindow.MoreAfter(null, pageSize = 0) }
    }

    @Test
    fun pagingThroughRandomDataVisitsEveryKeyExactlyOnceInOrder() {
        val rows = randomRows(Random(2026), count = 300)
        val expected =
            rows.sortedWith(
                compareByDescending<InboxItem> { it.reportedAt }
                    .thenBy { it.key.kind }
                    .thenBy { it.key.sourceId }
                    .thenBy { it.key.challengeId }
                    .thenBy { it.key.localId },
            )
        val sources = sourcesOf(rows)
        val shown = mutableListOf<InboxItem>()
        var cursor: InboxCursor? = null
        var page: InboxPage
        do {
            page = project(sources, shown.toList(), InboxWindow.MoreAfter(cursor, pageSize = 7))
            assertFalse(page.refreshRequired)
            assertTrue(page.items.isNotEmpty() || !page.moreAvailable, "a page with more rows must progress")
            shown += page.items
            cursor = page.cursor
        } while (page.moreAvailable)

        assertTrue(page.isEnd)
        assertEquals(expected.map { it.key }, shown.map { it.key })
    }
}
