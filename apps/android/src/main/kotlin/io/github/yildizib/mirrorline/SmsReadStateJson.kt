package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.sms.domain.SmsReadState
import org.json.JSONException
import org.json.JSONObject
import java.nio.charset.CharacterCodingException

internal object SmsReadStateJson {
    fun encode(state: SmsReadState): ByteArray =
        JSONObject()
            .put("kind", "sms-read")
            .put("version", 1)
            .put("challengeId", state.challengeId)
            .put("sourceId", state.sourceId)
            .put("sourceMessageId", state.sourceMessageId)
            .toString()
            .encodeToByteArray()

    fun decode(
        header: DeliveryHeader,
        payload: ByteArray,
    ): SmsReadState? =
        try {
            val event = JSONObject(payload.decodeToString(throwOnInvalidSequence = true))
            require(event.get("kind") == "sms-read" && event.get("version") == 1)
            SmsReadState(
                event.get("challengeId") as? String ?: "",
                event.get("sourceId") as? String ?: "",
                event.get("sourceMessageId") as? String ?: "",
            ).takeIf { it.matches(header) }
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        } catch (_: CharacterCodingException) {
            null
        }
}
