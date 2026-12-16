package io.github.yildizib.mirrorline.client.resources

import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.test.Test
import kotlin.test.assertEquals

// Texts that describe what a removal does. The Source keeps its own keys, so no text may say they are cleared.
class RemovalTextResourcesTest {
    @Test
    fun primaryDialogSaysTheSourceRemovesTheLinkInEnglish() {
        assertEquals(
            "The Source removes this link when it reconnects.",
            stringValue("values", "strings_devices.xml", "primary_link_removed_body"),
        )
    }

    @Test
    fun primaryDialogSaysTheSourceRemovesTheLinkInTurkish() {
        assertEquals(
            "Kaynak, yeniden bağlandığında bu bağlantıyı kaldırır.",
            stringValue("values-tr", "strings_devices.xml", "primary_link_removed_body"),
        )
    }

    @Test
    fun disconnectFailureIsShownInEnglish() {
        assertEquals(
            "Could not disconnect. Try again.",
            stringValue("values", "strings_source.xml", "source_disconnect_failed"),
        )
    }

    @Test
    fun disconnectFailureIsShownInTurkish() {
        assertEquals(
            "Bağlantı kesilemedi. Tekrar dene.",
            stringValue("values-tr", "strings_source.xml", "source_disconnect_failed"),
        )
    }

    @Test
    fun refusedLinkTextNamesExpiryInEnglish() {
        assertEquals(
            "The server refused this link. The Primary device may have changed or removed it, " +
                "or the link may have expired.",
            stringValue("values", "strings_source.xml", "source_link_refused"),
        )
    }

    @Test
    fun refusedLinkTextIsGrammaticalInTurkish() {
        assertEquals(
            "Sunucu bu bağlantıyı reddetti. Ana cihaz bağlantıyı değiştirmiş veya kaldırmış olabilir " +
                "ya da bağlantının süresi dolmuş olabilir.",
            stringValue("values-tr", "strings_source.xml", "source_link_refused"),
        )
    }

    private fun stringValue(
        language: String,
        file: String,
        name: String,
    ): String? {
        // Gradle runs JVM tests from the module directory, so the resource root is module-relative.
        val document =
            DocumentBuilderFactory
                .newInstance()
                .newDocumentBuilder()
                .parse(File("src/commonMain/composeResources/$language/$file"))
        val strings = document.getElementsByTagName("string")
        return (0 until strings.length)
            .map { strings.item(it) as Element }
            .firstOrNull { it.getAttribute("name") == name }
            ?.textContent
    }
}
