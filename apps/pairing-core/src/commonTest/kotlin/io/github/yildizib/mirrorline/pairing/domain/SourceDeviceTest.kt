package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class SourceDeviceTest {
    @Test
    fun `the model names its maker once`() {
        assertEquals("Samsung SM-A546B", SourceDevice.of("samsung", "SM-A546B", "14").model)
        assertEquals("Google Pixel 8", SourceDevice.of("Google", "Google Pixel 8", "15").model)
    }

    @Test
    fun `hidden and direction changing characters are removed`() {
        val device = SourceDevice.of("Acme", "Pho\u202Ene\u200B\n  One\u0000", "1\u20664")
        assertEquals(SourceDevice("Acme Phone One", "14"), device)
    }

    @Test
    fun `long text is cut between characters and empty text gets a fallback`() {
        val long = SourceDevice.of("", "ş".repeat(60), "1".repeat(40))
        assertEquals("ş".repeat(24), long.model)
        assertTrue(long.androidVersion.encodeToByteArray().size <= 16)
        assertEquals(SourceDevice("Android", "?"), SourceDevice.of("", "\u200B", " "))
    }

    @Test
    fun `text that was not cleaned is refused`() {
        for (model in listOf("", " Pixel", "Pixel  8", "Pixel\u202E", "x".repeat(49))) {
            assertFailsWith<IllegalArgumentException>(model) { SourceDevice(model, "14") }
        }
        assertFailsWith<IllegalArgumentException> { SourceDevice("Pixel", "1\n4") }
    }
}
