package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.json.JSONException
import org.json.JSONObject
import java.nio.charset.CharacterCodingException
import kotlin.time.Instant

internal object SmsEventJson {
    fun encode(event: SmsEvent): ByteArray =
        JSONObject()
            .put("kind", "sms")
            .put("version", event.version)
            .put("sim", JSONObject().put("slot", event.sim.slot).put("activationId", event.sim.activationId))
            .put("peerAddress", event.peerAddress ?: JSONObject.NULL)
            .put("direction", event.direction.name.lowercase())
            .put("occurredAt", event.occurredAt.toString())
            .put("body", event.body)
            .putContact(event.contact)
            .toString()
            .encodeToByteArray()

    fun decode(
        header: DeliveryHeader,
        payload: ByteArray,
    ): SmsEvent? = decodeStored(payload)?.takeIf { it.matches(header) }

    fun decodeStored(payload: ByteArray): SmsEvent? = decodePayload(payload)?.takeIf { it.version == SmsEvent.VERSION }

    private fun decodePayload(payload: ByteArray): SmsEvent? =
        try {
            JSONObject(payload.decodeToString(throwOnInvalidSequence = true))
                .event()
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        } catch (_: CharacterCodingException) {
            null
        }

    private fun JSONObject.event(): SmsEvent {
        require(string("kind") == "sms")
        val sim = getJSONObject("sim")
        val address = get("peerAddress").let { if (it == JSONObject.NULL) null else requireNotNull(it as? String) }
        val direction = string("direction")
        return SmsEvent(
            requireNotNull(get("version") as? Int),
            SmsSim(requireNotNull(sim.get("slot") as? Int), sim.string("activationId")),
            address,
            requireNotNull(SmsDirection.entries.firstOrNull { it.name.lowercase() == direction }),
            Instant.parse(string("occurredAt")),
            string("body"),
            contact(),
        )
    }

    private fun JSONObject.string(field: String): String = requireNotNull(get(field) as? String)
}
