package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class InboxIncompleteReadTest {
    private val m5 = item(InboxKind.Sms, "a", "m5", at = 500)
    private val m4 = item(InboxKind.Sms, "a", "m4", at = 400)
    private val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
    private val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
    private val m1 = item(InboxKind.Sms, "a", "m1", at = 100)

    @Test
    fun truncatedReadShowsReadableRowsNamesTheGapAndNeverEnds() {
        val page = firstPage(listOf(source("a", sms = InboxKindRead.Loaded(listOf(m5, m4), complete = false))))

        assertEquals(listOf("m5", "m4"), page.localIds())
        assertEquals(listOf(InboxGap.ReadIncomplete("a", "c", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun loadingReadWithNoRowsIsPartialNotEnd() {
        val page = firstPage(listOf(source("a", sms = InboxKindRead.Loaded(emptyList(), complete = false))))

        assertEquals(emptyList(), page.items)
        assertEquals(listOf(InboxGap.ReadIncomplete("a", "c", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun completedReadRemovesTheGapAndPagingLosesAndRepeatsNothing() {
        val truncated = listOf(source("a", sms = InboxKindRead.Loaded(listOf(m5, m4), complete = false)))
        val first = firstPage(truncated, pageSize = 2)
        val complete = listOf(source("a", sms = loaded(m5, m4, m3, m2, m1)))

        val rest = loadUntilEnd(complete, first.items, first.cursor, pageSize = 2)

        assertFalse(first.isEnd)
        assertEquals(listOf("m5", "m4", "m3", "m2", "m1"), rest.map { it.key.localId })
        assertEquals(emptyList(), firstPage(complete, pageSize = 2).gaps)
    }

    @Test
    fun incompleteRevokedLinkIsNotAGap() {
        val page =
            firstPage(
                listOf(
                    source("a", InboxScope.Revoked, sms = InboxKindRead.Loaded(listOf(m5), complete = false)),
                    source("b", sms = loaded(item(InboxKind.Sms, "b", "x", at = 90))),
                ),
            )

        assertEquals(listOf("x"), page.localIds())
        assertTrue(page.isEnd)
    }

    @Test
    fun filterExcludingTheIncompleteKindHidesItsGap() {
        val sources = listOf(source("a", sms = InboxKindRead.Loaded(listOf(m5), complete = false)))

        val callsOnly = firstPage(sources, filter = InboxFilter(kinds = setOf(InboxKind.Call)))

        assertTrue(callsOnly.isEnd)
    }
}
