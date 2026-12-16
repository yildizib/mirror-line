package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class InboxCompletenessTest {
    @Test
    fun failedKindKeepsLoadedRowsOnlyForItsVerifiedSource() {
        val previous =
            listOf(
                item(InboxKind.Sms, "a", "m1", at = 100),
                item(InboxKind.Call, "a", "c1", at = 90),
            )
        val sources =
            listOf(
                source("a", sms = InboxKindRead.Failed, calls = loaded(item(InboxKind.Call, "a", "c1", at = 90))),
            )

        val page = project(sources, previous, InboxWindow.MoreAfter(null, pageSize = 10))

        assertEquals(listOf("m1", "c1"), page.localIds())
        assertEquals(listOf(InboxGap.ReadFailed("a", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun successfulKindReadReplacesRowsAlreadyLoaded() {
        val previous = listOf(item(InboxKind.Sms, "a", "m1", at = 100))

        val page = project(listOf(source("a", sms = loaded())), previous, InboxWindow.MoreAfter(null, pageSize = 10))

        assertEquals(emptyList(), page.items)
        assertTrue(page.isEnd)
    }

    @Test
    fun unverifiedSourceRowsAreRemovedAndNamedAsAGap() {
        val previous = listOf(item(InboxKind.Sms, "a", "m1", at = 100))
        val other = item(InboxKind.Sms, "b", "x", at = 90)
        val window = InboxWindow.MoreAfter(null, pageSize = 10)

        val withRead =
            project(
                listOf(source("a", InboxScope.Unverified, sms = loaded(previous[0])), source("b", sms = loaded(other))),
                previous,
                window,
            )
        val withFailedRead =
            project(
                listOf(
                    source("a", InboxScope.Unverified, sms = InboxKindRead.Failed),
                    source("b", sms = loaded(other)),
                ),
                previous,
                window,
            )

        assertEquals(listOf("x"), withRead.localIds())
        assertEquals(listOf(InboxGap.UnverifiedSource("a")), withRead.gaps)
        assertFalse(withRead.isEnd)
        assertEquals(withRead, withFailedRead)
    }

    @Test
    fun revokedScopeRemovesRowsWithoutGapWithOrWithoutFailedRead() {
        val previous = listOf(item(InboxKind.Sms, "a", "m1", at = 100))
        val other = item(InboxKind.Sms, "b", "x", at = 90)
        val window = InboxWindow.MoreAfter(null, pageSize = 10)

        val withRead =
            project(
                listOf(source("a", InboxScope.Revoked, sms = loaded(previous[0])), source("b", sms = loaded(other))),
                previous,
                window,
            )
        val withFailedRead =
            project(
                listOf(
                    source("a", InboxScope.Revoked, sms = InboxKindRead.Failed, calls = InboxKindRead.Failed),
                    source("b", sms = loaded(other)),
                ),
                previous,
                window,
            )

        assertEquals(listOf("x"), withRead.localIds())
        assertTrue(withRead.isEnd)
        assertEquals(listOf("x"), withFailedRead.localIds())
        assertTrue(withFailedRead.isEnd)
    }

    @Test
    fun rowsOfASourceMissingFromTheLoadAreRemoved() {
        val previous = listOf(item(InboxKind.Sms, "gone", "m1", at = 100))

        val page =
            project(
                listOf(source("b", sms = loaded(item(InboxKind.Sms, "b", "x", at = 90)))),
                previous,
                InboxWindow.MoreAfter(null, pageSize = 10),
            )

        assertEquals(listOf("x"), page.localIds())
        assertTrue(page.isEnd)
    }

    @Test
    fun itemReportedUnderAnotherSourceIsIgnoredSoRevokedContentStaysHidden() {
        val page =
            firstPage(
                listOf(
                    source(
                        "b",
                        sms =
                            loaded(
                                item(InboxKind.Sms, "a", "m1", at = 100),
                                item(InboxKind.Sms, "b", "x", at = 90),
                            ),
                    ),
                ),
            )

        assertEquals(listOf("x"), page.localIds())
    }

    @Test
    fun filterExcludingTheFailedKindOrSourceHidesItsGap() {
        val sources =
            listOf(
                source("a", sms = loaded(item(InboxKind.Sms, "a", "m1", at = 100)), calls = InboxKindRead.Failed),
                source("b", sms = loaded(item(InboxKind.Sms, "b", "x", at = 90))),
            )

        val smsOnly = firstPage(sources, filter = InboxFilter(kinds = setOf(InboxKind.Sms)))
        val sourceBOnly = firstPage(sources, filter = InboxFilter(sourceIds = setOf("b")))
        val everything = firstPage(sources)

        assertEquals(listOf("m1", "x"), smsOnly.localIds())
        assertTrue(smsOnly.isEnd)
        assertEquals(listOf("x"), sourceBOnly.localIds())
        assertTrue(sourceBOnly.isEnd)
        assertEquals(listOf(InboxGap.ReadFailed("a", InboxKind.Call)), everything.gaps)
        assertFalse(everything.isEnd)
    }

    @Test
    fun emptyInboxWithEverySourceVerifiedIsEnd() {
        val page = firstPage(listOf(source("a")))

        assertEquals(emptyList(), page.items)
        assertNull(page.cursor)
        assertTrue(page.isEnd)
    }

    @Test
    fun emptyInboxWithAFailedReadIsPartialNotEnd() {
        val page = firstPage(listOf(source("a", sms = InboxKindRead.Failed)))

        assertEquals(emptyList(), page.items)
        assertEquals(listOf(InboxGap.ReadFailed("a", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }
}
