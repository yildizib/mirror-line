package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.time.Instant

class SmsRecordIdentityTest {
    private val record =
        SmsRecord(
            SmsHistoryScope(DeliveryDevice("account", "device", 1, "key"), "challenge", "source"),
            "message",
            SmsSim(0, "00000000-0000-4000-8000-000000000001"),
            SmsDirection.Incoming,
            "+10000000001",
            Instant.parse("2026-12-15T11:00:00Z"),
            isUnread = true,
            body = null,
            sourceContact = ContactCard("Source Name", null),
        )

    @Test
    fun theMainContactWinsOverTheSourceContact() {
        assertEquals("Main Name", record.identity(ContactCard("Main Name", null)).name)
    }

    @Test
    fun theSourceContactIsUsedWhenTheMainHasNone() {
        assertEquals("Source Name", record.identity().name)
        assertEquals("+10000000001", record.identity().number)
        assertEquals(null, record.copy(sourceContact = null).identity().name)
    }
}
