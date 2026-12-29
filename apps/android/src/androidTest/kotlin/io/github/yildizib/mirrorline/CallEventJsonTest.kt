package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import kotlin.time.Instant

class CallEventJsonTest {
    private val event =
        IncomingCallEvent(
            IncomingCallId(
                "00000000-0000-4000-8000-000000000001",
                "00000000-0000-4000-8000-000000000002",
                CallSim(0, "00000000-0000-4000-8000-000000000003"),
            ),
            1,
            Instant.parse("2026-12-15T11:00:00Z"),
            IncomingCallState.Ringing,
            "+10000000001",
        )

    @Test
    fun currentDecoderIgnoresAnUnknownField() {
        val json =
            JSONObject(CallEventJson.encode(event).decodeToString())
                .put("futureField", JSONObject().put("name", "x"))
        assertEquals(event, CallEventJson.decode(json.toString().encodeToByteArray()))
    }
}
