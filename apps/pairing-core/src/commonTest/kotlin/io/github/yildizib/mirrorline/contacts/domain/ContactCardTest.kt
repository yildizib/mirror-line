package io.github.yildizib.mirrorline.contacts.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ContactCardTest {
    private val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte(), 1, 2, 3)
    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1)

    @Test
    fun nameIsTrimmedCleanedAndCapped() {
        assertEquals("Ada Test", ContactCard.cleanName("  Ada\u0000 Test\n"))
        assertEquals("AdaTest", ContactCard.cleanName("Ada\u202ETest\u2066"))
        assertEquals("a".repeat(ContactCard.MAX_NAME_CHARS), ContactCard.cleanName("a".repeat(500)))
        assertNull(ContactCard.cleanName("   "))
        assertNull(ContactCard.cleanName("\u0007\u202E"))
    }

    @Test
    fun capNeverSplitsASurrogatePair() {
        val name = "a".repeat(ContactCard.MAX_NAME_CHARS - 1) + "\uD83D\uDE42"
        val cleaned = assertNotNull(ContactCard.cleanName(name))
        assertEquals(ContactCard.MAX_NAME_CHARS - 1, cleaned.length)
    }

    @Test
    fun cardRequiresACleanNameAndHidesItsValuesInText() {
        assertFailsWith<IllegalArgumentException> { ContactCard(" padded ", null) }
        assertFailsWith<IllegalArgumentException> { ContactCard("", null) }
        val card = ContactCard("Ada Test", ContactPhoto("image/jpeg", 8, 8, jpeg))
        assertFalse("Ada" in card.toString())
        assertFalse("255" in card.photo.toString())
    }

    @Test
    fun photoAcceptsOnlyBoundedJpegAndPng() {
        assertNotNull(ContactPhoto.orNull("image/jpeg", 128, 128, jpeg))
        assertNotNull(ContactPhoto.orNull("image/png", 256, 256, png))
        assertNull(ContactPhoto.orNull("image/gif", 8, 8, jpeg))
        assertNull(ContactPhoto.orNull("image/jpeg", 257, 8, jpeg))
        assertNull(ContactPhoto.orNull("image/jpeg", 8, 0, jpeg))
        assertNull(ContactPhoto.orNull("image/jpeg", 8, 8, png))
        assertNull(ContactPhoto.orNull("image/png", 8, 8, jpeg))
        assertNull(ContactPhoto.orNull("image/jpeg", 8, 8, ByteArray(0)))
        val big = jpeg + ByteArray(ContactPhoto.MAX_BYTES)
        assertNull(ContactPhoto.orNull("image/jpeg", 8, 8, big))
        assertFailsWith<IllegalArgumentException> { ContactPhoto("image/jpeg", 8, 8, big) }
    }

    @Test
    fun photosCompareByContentAndTheSourceBudgetIsSmallerThanTheAcceptLimit() {
        assertEquals(ContactPhoto("image/jpeg", 8, 8, jpeg), ContactPhoto("image/jpeg", 8, 8, jpeg.copyOf()))
        assertEquals(
            ContactPhoto("image/jpeg", 8, 8, jpeg).hashCode(),
            ContactPhoto("image/jpeg", 8, 8, jpeg.copyOf()).hashCode(),
        )
        assertFalse(ContactPhoto("image/jpeg", 8, 8, jpeg) == ContactPhoto("image/jpeg", 9, 8, jpeg))
        assertFalse(ContactPhoto("image/jpeg", 8, 8, jpeg).equals("x"))
        assertTrue(ContactPhoto.SEND_BYTES < ContactPhoto.MAX_BYTES)
        assertTrue(ContactPhoto("image/jpeg", 8, 8, jpeg).fitsSendBudget)
        assertFalse(ContactPhoto("image/jpeg", 8, 8, jpeg + ByteArray(ContactPhoto.SEND_BYTES)).fitsSendBudget)
    }

    @Test
    fun cardOrNullDropsABadNameButKeepsTheCardWithoutABadPhoto() {
        assertNull(ContactCard.orNull("  ", null))
        assertEquals(ContactCard("Ada", null), ContactCard.orNull(" Ada ", null))
    }
}
