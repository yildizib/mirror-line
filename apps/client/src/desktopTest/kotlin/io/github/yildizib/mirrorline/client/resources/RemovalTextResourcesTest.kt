package io.github.yildizib.mirrorline.client.resources

import kotlin.test.Test
import kotlin.test.assertEquals

// Texts that describe what a removal does. The Source keeps its own keys, so no text may say they are cleared.
class RemovalTextResourcesTest {
    @Test
    fun primaryDialogSaysTheSourceRemovesTheLinkInEnglish() {
        assertEquals(
            "The Source removes this link when it reconnects.",
            stringResourceValue("values", "strings_devices.xml", "primary_link_removed_body"),
        )
    }

    @Test
    fun primaryDialogSaysTheSourceRemovesTheLinkInTurkish() {
        assertEquals(
            "Kaynak, yeniden bağlandığında bu bağlantıyı kaldırır.",
            stringResourceValue("values-tr", "strings_devices.xml", "primary_link_removed_body"),
        )
    }

    @Test
    fun disconnectFailureIsShownInEnglish() {
        assertEquals(
            "Could not disconnect. Try again.",
            stringResourceValue("values", "strings_source.xml", "source_disconnect_failed"),
        )
    }

    @Test
    fun disconnectFailureIsShownInTurkish() {
        assertEquals(
            "Bağlantı kesilemedi. Tekrar dene.",
            stringResourceValue("values-tr", "strings_source.xml", "source_disconnect_failed"),
        )
    }

    @Test
    fun refusedLinkTextNamesExpiryInEnglish() {
        assertEquals(
            "The server refused this link. The Primary device may have changed or removed it, " +
                "or the link may have expired.",
            stringResourceValue("values", "strings_source.xml", "source_link_refused"),
        )
    }

    @Test
    fun refusedLinkTextIsGrammaticalInTurkish() {
        assertEquals(
            "Sunucu bu bağlantıyı reddetti. Ana cihaz bağlantıyı değiştirmiş veya kaldırmış olabilir " +
                "ya da bağlantının süresi dolmuş olabilir.",
            stringResourceValue("values-tr", "strings_source.xml", "source_link_refused"),
        )
    }
}
