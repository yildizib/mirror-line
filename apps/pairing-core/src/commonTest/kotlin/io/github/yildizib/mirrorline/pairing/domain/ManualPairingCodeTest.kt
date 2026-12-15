package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class ManualPairingCodeTest {
    @Test
    fun acceptsCaseInsensitiveCodesWithAnOptionalMiddleSeparator() {
        assertEquals("ABCD2345", ManualPairingCode.normalize(" abcd-2345 "))
        assertEquals("ABCD2345", ManualPairingCode.normalize("ABCD2345"))
        assertEquals("ABCD-2345", ManualPairingCode.display("ABCD2345"))
    }

    @Test
    fun rejectsAmbiguousCharactersAndIncorrectGrouping() {
        listOf("ABC-O2345", "ABCD-0234", "ABCD-1234", "ABCI-2345", "ABC-2345", "ABCＤ-2345").forEach {
            assertNull(ManualPairingCode.normalize(it), it)
        }
    }
}
