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
            "Kaynak Telefon yeniden bağlandığında bu bağlantıyı kaldırır.",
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
            "The server refused this link. The Main Phone may have changed or removed it, " +
                "or the link may have expired.",
            stringResourceValue("values", "strings_source.xml", "source_link_refused"),
        )
    }

    @Test
    fun refusedLinkTextIsGrammaticalInTurkish() {
        assertEquals(
            "Sunucu bu bağlantıyı reddetti. Ana Telefon bağlantıyı değiştirmiş veya kaldırmış olabilir " +
                "ya da bağlantının süresi dolmuş olabilir.",
            stringResourceValue("values-tr", "strings_source.xml", "source_link_refused"),
        )
    }

    @Test
    fun linkChangeDialogTitleAndButtonsAreLocalized() {
        val expected =
            mapOf(
                "values" to listOf("Confirm Source link change", "Confirm", "Cancel"),
                "values-tr" to listOf("Kaynak bağlantısı değişikliğini onayla", "Onayla", "Vazgeç"),
            )
        val keys = listOf("primary_link_change_title", "primary_link_change_confirm", "primary_link_change_cancel")
        expected.forEach { (folder, texts) ->
            keys.zip(texts).forEach { (key, text) ->
                assertEquals(text, stringResourceValue(folder, "strings_devices.xml", key))
            }
        }
    }

    @Test
    fun unconfirmedChangeNoticeStartsWithWhatHappenedInBothLanguages() {
        assertEquals(
            "The Source link was not changed because this phone's screen lock did not confirm it.",
            stringResourceValue("values", "strings_devices.xml", "primary_link_change_not_confirmed")
                ?.substringBefore(" Set a screen lock"),
        )
        assertEquals(
            "Bu telefonun ekran kilidi onaylamadığı için Kaynak bağlantısı değiştirilmedi.",
            stringResourceValue("values-tr", "strings_devices.xml", "primary_link_change_not_confirmed")
                ?.substringBefore(" Telefonda"),
        )
    }
}
