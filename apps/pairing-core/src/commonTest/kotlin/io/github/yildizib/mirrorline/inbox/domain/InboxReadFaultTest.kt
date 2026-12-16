package io.github.yildizib.mirrorline.inbox.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class InboxReadFaultTest {
    @Test
    fun foreignItemMakesTheWholeKindReadFailedInsteadOfEnding() {
        val foreign = item(InboxKind.Sms, "a", "m1", at = 100)
        val own = item(InboxKind.Sms, "b", "x", at = 90)

        val page = firstPage(listOf(source("b", sms = loaded(foreign, own))))

        assertEquals(emptyList(), page.localIds())
        assertEquals(listOf(InboxGap.ReadFailed("b", "c", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }

    @Test
    fun conflictingVersionsAtOneRevisionFailTheKindReadInsteadOfChoosingText() {
        val one = item(InboxKind.Sms, "b", "m1", at = 100).copy(title = "one")
        val two = item(InboxKind.Sms, "b", "m1", at = 100).copy(title = "two")

        val page = firstPage(listOf(source("b", sms = loaded(one, two))))

        assertEquals(emptyList(), page.localIds())
        assertEquals(listOf(InboxGap.ReadFailed("b", "c", InboxKind.Sms)), page.gaps)
        assertFalse(page.isEnd)
    }
}
