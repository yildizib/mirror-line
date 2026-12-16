package io.github.yildizib.mirrorline.client.resources

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

// The removal and forget copy, read from the resource files.
class RemovalCopyTextTest {
    // Reverting any of these to the old "Main" or "keys" wording must fail. Composable-only texts (titles,
    // buttons) have no resource and are covered only by UI tests.
    @Test
    fun forgetBodyUsesThePrimaryDeviceWordingInEnglish() {
        assertEquals(
            "Sharing stops on this phone. Unsent items of this link are deleted. Original SMS, calls and " +
                "notifications on this phone stay. The Primary device may still list this phone until it is " +
                "removed there. A new pairing is needed to link again.",
            stringResourceValue("values", "strings_source.xml", "source_forget_body"),
        )
    }

    @Test
    fun forgetBodyUsesThePrimaryDeviceWordingInTurkish() {
        assertEquals(
            "Bu telefonda paylaşım durur. Bu bağlantının gönderilmemiş öğeleri silinir. " +
                "Bu telefondaki orijinal " +
                "SMS, arama ve bildirimler kalır. Ana cihaz, bu telefonu orada kaldırana kadar listeleyebilir. " +
                "Yeniden bağlanmak için yeni bir eşleştirme gerekir.",
            stringResourceValue("values-tr", "strings_source.xml", "source_forget_body"),
        )
    }

    @Test
    fun removedLinkTextInEnglish() {
        assertEquals(
            "Source disconnected. This link was removed from this phone.",
            stringResourceValue("values", "strings_source.xml", "source_link_removed"),
        )
    }

    @Test
    fun removedLinkTextInTurkish() {
        assertEquals(
            "Kaynak bağlantısı kesildi. Bu bağlantı bu telefondan kaldırıldı.",
            stringResourceValue("values-tr", "strings_source.xml", "source_link_removed"),
        )
    }

    @Test
    fun disconnectDialogBodyDoesNotClaimTheKeysAreCleared() {
        val english = stringResourceValue("values", "strings_source.xml", "source_disconnect_body")
        assertEquals(
            "MirrorLine removes this Source link from this phone. Original device data stays on this device.",
            english,
        )
        assertFalse(english!!.contains("key"), "the dialog never says device keys are cleared")
        assertEquals(
            "MirrorLine bu Source bağlantısını bu telefondan kaldırır. " +
                "Orijinal cihaz verileri bu telefonda kalır.",
            stringResourceValue("values-tr", "strings_source.xml", "source_disconnect_body"),
        )
    }
}
