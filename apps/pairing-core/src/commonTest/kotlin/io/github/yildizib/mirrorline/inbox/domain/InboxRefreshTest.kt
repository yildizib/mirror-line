package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Instant

class InboxRefreshTest {
    @Test
    fun revisedItemThatMovesAboveUnseenCursorIsShownOnceByRefresh() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 2)
        val revisedM1 = m1.copy(revision = 2, reportedAt = Instant.fromEpochSeconds(400))
        val snapshot = listOf(source("a", sms = loaded(m3, m2, revisedM1)))

        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))

        assertEquals(listOf("m1", "m3", "m2"), refreshed.localIds())
        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertFalse(more.isEnd)
    }

    @Test
    fun revisedItemAlreadyShownRequiresRefreshAndIsNotDuplicated() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 3)
        val revisedM2 = m2.copy(revision = 2, reportedAt = Instant.fromEpochSeconds(400))
        val snapshot = listOf(source("a", sms = loaded(m3, revisedM2, m1)))

        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))

        assertEquals(listOf("m2", "m3", "m1"), refreshed.localIds())
        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertFalse(more.isEnd)
    }

    @Test
    fun removedBoundaryRequiresRefreshThenPagesFromTheSurvivingRow() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2, m1))), pageSize = 2)
        val snapshot = listOf(source("a", sms = loaded(m3, m1)))

        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))
        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val rest = loadUntilEnd(snapshot, refreshed.items, refreshed.cursor, pageSize = 2)

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertEquals(listOf("m3"), refreshed.localIds())
        assertEquals(listOf("m3", "m1"), rest.map { it.key.localId })
    }

    @Test
    fun revisedShownRowMovingBelowCursorIsNotReturnedAgain() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val movedM3 = m3.copy(revision = 2, reportedAt = Instant.fromEpochSeconds(150))

        val snapshot = listOf(source("a", sms = loaded(movedM3, m2)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, 2))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
        assertFalse(more.isEnd)
    }

    @Test
    fun shownRowWithNewerRevisionRequiresRefreshBeforeAppending() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)

        val more =
            project(
                listOf(source("a", sms = loaded(m3, m2.copy(revision = 2)))),
                shown.items,
                InboxWindow.MoreAfter(shown.cursor, 2),
            )

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
    }

    @Test
    fun refreshThenLoadMoreUntilEndWithRemovedBoundaryAndLateInsert() {
        val rows = (6 downTo 1).map { item(InboxKind.Sms, "b", "m$it", at = it * 100L) }
        val shown = firstPage(listOf(source("b", sms = loaded(*rows.toTypedArray()))), pageSize = 2)
        val late = item(InboxKind.Sms, "b", "late", at = 550)
        val tail = item(InboxKind.Sms, "b", "tail", at = 50)
        val kept = rows.filterNot { it.key.localId == "m5" } + late + tail
        val snapshot = listOf(source("b", sms = loaded(*kept.toTypedArray())))

        val blocked = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))
        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val rest = loadUntilEnd(snapshot, refreshed.items, refreshed.cursor, pageSize = 2)

        assertTrue(blocked.refreshRequired)
        assertEquals(listOf("m6", "late"), refreshed.localIds())
        assertEquals(listOf("m6", "late", "m4", "m3", "m2", "m1", "tail"), rest.map { it.key.localId })
    }

    @Test
    fun emptyRefreshThenLoadMoreStillPagesFromTheBoundary() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val tail = item(InboxKind.Sms, "a", "tail", at = 50)
        val snapshot = listOf(source("a", sms = loaded(m1, tail)))

        val blocked = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))
        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val rest = loadUntilEnd(snapshot, refreshed.items, refreshed.cursor, pageSize = 2)

        assertTrue(blocked.refreshRequired)
        assertEquals(emptyList(), refreshed.items)
        assertEquals(shown.cursor, refreshed.cursor)
        assertEquals(listOf("m1", "tail"), rest.map { it.key.localId })
    }

    @Test
    fun kindFailingBetweenPagesThenRecoveringAddsTheRowsOnlyThroughRefresh() {
        val sms =
            listOf(
                item(InboxKind.Sms, "a", "s5", at = 500),
                item(InboxKind.Sms, "a", "s3", at = 300),
                item(InboxKind.Sms, "a", "s1", at = 100),
            )
        val calls = listOf(item(InboxKind.Call, "a", "c4", at = 400), item(InboxKind.Call, "a", "c2", at = 200))
        val sources = listOf(source("a", sms = loaded(*sms.toTypedArray()), calls = loaded(*calls.toTypedArray())))
        val first = firstPage(sources, pageSize = 2)

        val failing = listOf(source("a", sms = InboxKindRead.Failed, calls = loaded(*calls.toTypedArray())))
        val second = project(failing, first.items, InboxWindow.MoreAfter(first.cursor, pageSize = 2))
        val recovered = listOf(source("a", sms = loaded(*sms.toTypedArray()), calls = loaded(*calls.toTypedArray())))
        val blocked = project(recovered, second.items, InboxWindow.MoreAfter(second.cursor, pageSize = 2))
        val refreshed = project(recovered, second.items, InboxWindow.UpTo(checkNotNull(second.cursor)))
        val rest = loadUntilEnd(recovered, refreshed.items, refreshed.cursor, pageSize = 2)

        assertEquals(listOf("s5", "c4"), first.localIds())
        assertEquals(listOf("c2"), second.localIds())
        assertEquals(listOf(InboxGap.ReadFailed("a", "c", InboxKind.Sms)), second.gaps)
        assertFalse(second.isEnd)
        assertTrue(blocked.refreshRequired)
        assertEquals(listOf("s5", "c4", "s3", "c2"), refreshed.localIds())
        assertEquals(listOf("s5", "c4", "s3", "c2", "s1"), rest.map { it.key.localId })
    }

    @Test
    fun unchangedDataNeverRequestsRefreshAfterRefresh() {
        val rows = (1..9).map { item(InboxKind.Sms, "a", "m$it", at = it * 10L) }
        val sources = listOf(source("a", sms = loaded(*rows.toTypedArray())))
        val first = firstPage(sources, pageSize = 4)
        var refreshed = project(sources, first.items, InboxWindow.UpTo(checkNotNull(first.cursor)))

        repeat(3) {
            val more = project(sources, refreshed.items, InboxWindow.MoreAfter(refreshed.cursor, pageSize = 4))
            assertFalse(more.refreshRequired)
            refreshed = project(sources, refreshed.items, InboxWindow.UpTo(checkNotNull(refreshed.cursor)))
            assertEquals(first.localIds(), refreshed.localIds())
        }
        assertEquals(
            rows.reversed().map { it.key.localId },
            loadUntilEnd(sources, refreshed.items, refreshed.cursor, 4).map { it.key.localId },
        )
    }

    @Test
    fun sameRevisionWithChangedTitleRequiresRefreshBeforeAppending() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val edited = listOf(source("a", sms = loaded(m3, m2.copy(title = "edited"))))

        val more = project(edited, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
    }

    @Test
    fun visibleChangeRefreshedOnceThenPagingDoesNotLoop() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val m1 = item(InboxKind.Sms, "a", "m1", at = 100)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val edited = listOf(source("a", sms = loaded(m3, m2.copy(title = "edited"), m1)))

        val refreshed = project(edited, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val more = project(edited, refreshed.items, InboxWindow.MoreAfter(refreshed.cursor, pageSize = 2))

        assertEquals(listOf("m3", "m2"), refreshed.localIds())
        assertFalse(more.refreshRequired)
        assertEquals(listOf("m1"), more.localIds())
        assertTrue(more.isEnd)
    }

    @Test
    fun shownRowMovingBelowCursorWithSameRevisionRequiresRefresh() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val moved = m3.copy(reportedAt = Instant.fromEpochSeconds(150))

        val snapshot = listOf(source("a", sms = loaded(moved, m2)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, 2))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
    }

    @Test
    fun sameRevisionPreviewChangeRequiresRefreshBeforeAppending() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val edited = listOf(source("a", sms = loaded(m3, m2.copy(preview = "edited preview"))))

        val more = project(edited, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
    }

    @Test
    fun sameRevisionReportedTimeChangeAboveCursorRequiresRefreshBeforeAppending() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val retimed = m3.copy(reportedAt = Instant.fromEpochSeconds(350))

        val snapshot = listOf(source("a", sms = loaded(retimed, m2)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, 2))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
    }

    @Test
    fun sameRevisionOpenReferenceChangeRequiresRefreshBeforeAppending() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val relinked = m2.copy(openRef = InboxOpenRef("open-a-m2-new"))

        val snapshot = listOf(source("a", sms = loaded(m3, relinked)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, 2))

        assertEquals(emptyList(), more.items)
        assertTrue(more.refreshRequired)
    }
}
