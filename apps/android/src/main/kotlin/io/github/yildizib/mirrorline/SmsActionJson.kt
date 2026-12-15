package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsSendSlotsResult
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.nio.charset.CharacterCodingException
import kotlin.time.Instant

internal object SmsActionJson {
    fun encodeCommand(action: SmsAction): ByteArray {
        val json = action.operation.json("sms-command")
        when (val destination = action.destination) {
            is SmsDestination.Reply -> json.put("originalMessageId", destination.originalMessageId)
            is SmsDestination.New -> json.put("address", destination.address)
        }
        return json
            .put("slot", action.sim.slot)
            .put("activationId", action.sim.activationId)
            .put("body", action.body)
            .bytes()
    }

    fun decodeCommand(
        header: DeliveryHeader,
        payload: ByteArray,
        now: Instant,
    ): SmsAction? =
        decode(payload) { json ->
            val operation = json.operation("sms-command", header, DeliveryPurpose.Action, now)
            val destination =
                if (operation.permission == SmsPermission.Reply) {
                    require(!json.has("address"))
                    SmsDestination.Reply(json.string("originalMessageId"))
                } else {
                    require(!json.has("originalMessageId"))
                    SmsDestination.New(json.string("address"))
                }
            val sim = SmsSim(requireNotNull(json.get("slot") as? Int), json.string("activationId"))
            SmsAction(operation, sim, destination, json.string("body"))
        }

    fun encodeLookup(operation: SmsOperation): ByteArray = operation.json("sms-status-query").bytes()

    fun decodeLookup(
        header: DeliveryHeader,
        payload: ByteArray,
        now: Instant,
    ): SmsOperation? =
        decode(payload) {
            require(!it.has("body") && !it.has("address") && !it.has("originalMessageId"))
            it.operation("sms-status-query", header, DeliveryPurpose.Action, now)
        }

    fun encodeReport(report: SmsActionResult.Reported): ByteArray =
        report.operation
            .json("sms-status")
            .put("status", report.status.name.lowercase())
            .bytes()

    fun decodeReport(
        header: DeliveryHeader,
        payload: ByteArray,
        now: Instant,
    ): SmsActionResult.Reported? =
        decode(payload) { json ->
            val operation = json.operation("sms-status", header, DeliveryPurpose.ActionResult, now)
            val status = json.string("status")
            SmsActionResult.Reported(
                operation,
                SmsActionStatus.entries.firstOrNull { it.name.lowercase() == status }
                    ?: throw IllegalArgumentException("Unknown SMS operation status."),
            )
        }

    fun encodeSendSlotQuery(operation: SmsOperation): ByteArray = operation.json("sms-send-slots-query").bytes()

    fun decodeSendSlotQuery(
        header: DeliveryHeader,
        payload: ByteArray,
        now: Instant,
    ): SmsOperation? =
        decode(payload) { json ->
            require(!json.has("body") && !json.has("address") && !json.has("originalMessageId"))
            json
                .operation("sms-send-slots-query", header, DeliveryPurpose.Action, now)
                .also { require(it.permission == SmsPermission.Send) }
        }

    fun encodeSendSlots(
        operation: SmsOperation,
        sims: List<SmsSim>,
    ): ByteArray {
        val slots = JSONArray()
        sims.forEach { slots.put(JSONObject().put("slot", it.slot).put("activationId", it.activationId)) }
        return operation.json("sms-send-slots").put("slots", slots).bytes()
    }

    fun decodeSendSlots(
        header: DeliveryHeader,
        payload: ByteArray,
        now: Instant,
    ): SmsSendSlotsResult.Available? =
        decode(payload) { json ->
            val operation = json.operation("sms-send-slots", header, DeliveryPurpose.ActionResult, now)
            require(operation.permission == SmsPermission.Send)
            val slots = json.getJSONArray("slots")
            val sims =
                List(slots.length()) { index ->
                    val item = slots.getJSONObject(index)
                    SmsSim(requireNotNull(item.get("slot") as? Int), item.string("activationId"))
                }
            require(sims.distinctBy(SmsSim::slot).size == sims.size)
            SmsSendSlotsResult.Available(operation, sims.sortedBy(SmsSim::slot))
        }
}

private fun SmsOperation.json(kind: String): JSONObject =
    JSONObject()
        .put("kind", kind)
        .put("version", version)
        .put("challengeId", scope.challengeId)
        .put("primaryId", scope.primaryId)
        .put("sourceId", scope.sourceId)
        .put("generation", scope.generation)
        .put("operationId", operationId)
        .put("permission", permission.sharingPermission.id)

private fun JSONObject.operation(
    kind: String,
    header: DeliveryHeader,
    purpose: DeliveryPurpose,
    now: Instant,
): SmsOperation {
    require(string("kind") == kind)
    val generation = get("generation")
    require(generation is Int || generation is Long)
    val scope =
        SmsActionScope(
            string("challengeId"),
            string("primaryId"),
            string("sourceId"),
            (generation as Number).toLong(),
        )
    val permission = string("permission")
    return SmsOperation(
        scope,
        string("operationId"),
        requireNotNull(SmsPermission.entries.firstOrNull { it.sharingPermission.id == permission }),
        requireNotNull(get("version") as? Int),
    ).also { require(it.matches(header, purpose, now)) }
}

private fun JSONObject.string(field: String): String = requireNotNull(get(field) as? String)

private fun JSONObject.bytes(): ByteArray = toString().encodeToByteArray()

private inline fun <T> decode(
    payload: ByteArray,
    parse: (JSONObject) -> T,
): T? =
    try {
        parse(JSONObject(payload.decodeToString(throwOnInvalidSequence = true)))
    } catch (_: JSONException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    } catch (_: CharacterCodingException) {
        null
    }
