package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.time.Instant

class CallHistoryIdentityTest {
    private val entry =
        CallHistoryEntry(
            CallHistoryScope(DeliveryDevice("account", "device", 1, "key"), "challenge", "source", false),
            IncomingCallEvent(
                IncomingCallId(
                    "00000000-0000-4000-8000-000000000001",
                    "00000000-0000-4000-8000-000000000002",
                    CallSim(0, "00000000-0000-4000-8000-000000000003"),
                ),
                0,
                Instant.parse("2026-12-15T11:00:00Z"),
                IncomingCallState.Ringing,
                "+10000000001",
                contact = ContactCard("Source Name", null),
            ),
        )

    @Test
    fun theMainContactWinsOverTheSourceContact() {
        assertEquals("Main Name", entry.identity(ContactCard("Main Name", null)).name)
    }

    @Test
    fun theSourceContactIsUsedWhenTheMainHasNone() {
        assertEquals("Source Name", entry.identity().name)
        assertEquals("+10000000001", entry.identity().number)
    }

    @Test
    fun withoutAnyContactOrNumberNothingIsInvented() {
        val bare = entry.copy(event = entry.event.copy(caller = null, contact = null))
        assertEquals(null, bare.identity().name)
        assertEquals(null, bare.identity().number)
    }
}
