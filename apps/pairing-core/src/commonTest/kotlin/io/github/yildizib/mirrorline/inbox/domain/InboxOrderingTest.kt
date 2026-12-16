package io.github.yildizib.mirrorline.inbox.domain

import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class InboxOrderingTest {
    @Test
    fun sameLocalIdFromTwoSourcesWithEqualTimesStaysDistinct() {
        val sources =
            listOf(
                source("source-b", sms = loaded(item(InboxKind.Sms, "source-b", "m1", at = 100))),
                source("source-a", sms = loaded(item(InboxKind.Sms, "source-a", "m1", at = 100))),
            )

        val page = firstPage(sources)

        assertEquals(listOf("Sms/source-a/c/m1", "Sms/source-b/c/m1"), page.labels())
        assertTrue(page.isEnd)
    }

    @Test
    fun equalTimesOrderBySmsCallNotificationThenSourceChallengeAndLocalId() {
        val sources =
            listOf(
                source("a", sms = loaded(item(InboxKind.Sms, "a", "s2", at = 100, challenge = "z")))
                    .copy(challengeId = "z"),
                source("a", sms = loaded(item(InboxKind.Sms, "a", "s1", at = 100, challenge = "y")))
                    .copy(challengeId = "y"),
                source(
                    "a",
                    calls = loaded(item(InboxKind.Call, "a", "c1", at = 100)),
                    notifications = loaded(item(InboxKind.Notification, "a", "n1", at = 100)),
                ),
                source("b", sms = loaded(item(InboxKind.Sms, "b", "s1", at = 100))),
            )

        assertEquals(
            listOf("Sms/a/y/s1", "Sms/a/z/s2", "Sms/b/c/s1", "Call/a/c/c1", "Notification/a/c/n1"),
            firstPage(sources).labels(),
        )
    }

    @Test
    fun shuffledInputGivesTheSameOrderAndPage() {
        val sources = sourcesOf(randomRows(Random(11), count = 60))

        val expected = firstPage(sources, pageSize = 25)
        val shuffled = firstPage(shuffledSnapshot(sources, Random(3)), pageSize = 25)

        assertEquals(expected, shuffled)
    }

    @Test
    fun duplicateKeyAppearsOnceWithTheHighestRevisionInAnyInputOrder() {
        val base = item(InboxKind.Sms, "a", "m1", at = 100)
        val older = base.copy(revision = 1, title = "old")
        val middle = base.copy(revision = 2, title = "middle")
        val newer = base.copy(revision = 3, title = "new")

        val forward = firstPage(listOf(source("a", sms = loaded(older, middle, newer))))
        val reverse = firstPage(listOf(source("a", sms = loaded(newer, middle, older))))

        assertEquals(listOf("new"), forward.items.map { it.title })
        assertEquals(forward, reverse)
    }

    @Test
    fun identicalDuplicatesAreAcceptedAsOneRow() {
        val row = item(InboxKind.Sms, "a", "m1", at = 100)

        val page = firstPage(listOf(source("a", sms = loaded(row, row))))

        assertEquals(listOf("m1"), page.localIds())
        assertTrue(page.isEnd)
    }
}
