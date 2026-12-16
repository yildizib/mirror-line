package io.github.yildizib.mirrorline.client.resources

import kotlinx.coroutines.runBlocking
import org.jetbrains.compose.resources.getString
import kotlin.test.Test
import kotlin.test.assertEquals

class ResolvedStringTextTest {
    @Test
    fun expiredNextStepResolvesToPlainTextWithAPlainApostrophe() {
        val text = runBlocking { getString(Res.string.pairing_source_link_expired_next_step) }
        val expected =
            "Check this phone's date and time first. " +
                "If they are correct, remove this link, then pair the Source again."
        assertEquals(expected, text)
    }
}
