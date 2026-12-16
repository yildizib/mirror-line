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
    fun lateEventInsideTheWindowAppearsInPlaceOnRefreshOnly() {
        val m3 = item(InboxKind.Sms, "a", "m3", at = 300)
        val m2 = item(InboxKind.Sms, "a", "m2", at = 200)
        val shown = firstPage(listOf(source("a", sms = loaded(m3, m2))), pageSize = 2)
        val late = item(InboxKind.Sms, "a", "late", at = 250)
        val snapshot = listOf(source("a", sms = loaded(m3, late, m2)))

        val refreshed = project(snapshot, shown.items, InboxWindow.UpTo(checkNotNull(shown.cursor)))
        val more = project(snapshot, shown.items, InboxWindow.MoreAfter(shown.cursor, pageSize = 2))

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
    fun seededPagingWithDuplicatesVisitsEveryKeyExactlyOnceInTheStatedOrder() {
        val random = Random(2026)
        val base = randomRows(random, count = 300)
        val revised =
            base.take(30).map {
                it.copy(revision = 2, reportedAt = Instant.fromEpochSeconds(random.nextLong(0, 25)))
            }
        val identical = base.take(15)
        val rows = base + revised + identical

        val expected =
            rows
                .groupBy { it.key }
                .values
                .map { versions -> versions.maxBy { it.revision } }
                .sortedBy { independentSortText(it) }
        val shown = loadUntilEnd(sourcesOf(rows), emptyList(), null, pageSize = 7)

        assertEquals(expected.map { it.key }, shown.map { it.key })
        assertEquals(expected, shown)
        assertEquals(expected.size, shown.map { it.key }.toSet().size)
    }

    /** Oracle written as text: fixed-width time (newest first), kind rank, then the remaining identifiers. */
    private fun independentSortText(item: InboxItem): String =
        listOf(
            (1_000_000L - item.reportedAt.epochSeconds).toString().padStart(9, '0'),
            item.key.kind.ordinal
                .toString(),
            item.key.sourceId,
            item.key.challengeId,
            item.key.localId,
        ).joinToString("|")
}
