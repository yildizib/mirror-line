package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import org.json.JSONException
import org.json.JSONObject
import java.nio.charset.CharacterCodingException
import kotlin.time.Instant

internal object CallEventJson {
    fun encode(event: IncomingCallEvent): ByteArray =
        JSONObject()
            .put("kind", "incoming-call")
            .put("version", event.version)
            .put("source", event.call.sourceId)
            .put("id", event.call.callId)
            .put("slot", event.call.sim.slot)
            .put("activation", event.call.sim.activationId)
            .put("revision", event.revision)
            .put("observedAt", event.observedAt.toString())
            .put("state", event.state.name)
            .put("caller", event.caller ?: JSONObject.NULL)
            .putContact(event.contact)
            .toString()
            .encodeToByteArray()

    fun decode(payload: ByteArray): IncomingCallEvent? =
        try {
            JSONObject(payload.decodeToString(throwOnInvalidSequence = true)).event()
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        } catch (_: CharacterCodingException) {
            null
        }

    private fun JSONObject.event(): IncomingCallEvent {
        require(text("kind") == "incoming-call")
        val version = requireNotNull(get("version") as? Int)
        require(version == IncomingCallEvent.VERSION)
        val sim = CallSim(requireNotNull(get("slot") as? Int), text("activation"))
        val revision = get("revision")
        require(revision is Int || revision is Long)
        val caller = get("caller")
        require(caller == JSONObject.NULL || caller is String)
        return IncomingCallEvent(
            IncomingCallId(text("source"), text("id"), sim),
            (revision as Number).toLong(),
            Instant.parse(text("observedAt")),
            IncomingCallState.valueOf(text("state")),
            caller as? String,
            version,
            contact(),
        )
    }

    private fun JSONObject.text(key: String): String = requireNotNull(get(key) as? String)
}
