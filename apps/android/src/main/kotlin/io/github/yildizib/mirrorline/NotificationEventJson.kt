package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.nio.charset.CharacterCodingException
import kotlin.time.Instant

internal object NotificationEventJson {
    fun encode(event: MirroredNotification): ByteArray =
        JSONObject()
            .put("kind", "app-notification")
            .put("version", event.version)
            .put("source", event.notification.sourceId)
            .put("app", event.notification.app.id)
            .put("instance", event.notification.instance)
            .put("revision", event.revision)
            .put("observedAt", event.observedAt.toString())
            .put("content", event.content?.json() ?: JSONObject.NULL)
            .toString()
            .encodeToByteArray()

    fun decode(payload: ByteArray): MirroredNotification? {
        if (payload.size > DeliveryEnvelope.MAX_PLAINTEXT_BYTES) return null
        return try {
            JSONObject(payload.decodeToString(throwOnInvalidSequence = true)).event()
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        } catch (_: CharacterCodingException) {
            null
        }
    }

    private fun JSONObject.event(): MirroredNotification {
        require(text("kind") == "app-notification" && get("version") == MirroredNotification.VERSION)
        val id = NotificationId(text("source"), NotificationApp(text("app")), text("instance"))
        val revision = get("revision")
        require(revision is Int || revision is Long)
        val content = get("content")
        require(content == JSONObject.NULL || content is JSONObject)
        return MirroredNotification(
            id,
            (revision as Number).toLong(),
            Instant.parse(text("observedAt")),
            (content as? JSONObject)?.content(),
        )
    }

    private fun JSONObject.content(): NotificationContent {
        val messages = requireNotNull(get("messages") as? JSONArray)
        val entries =
            List(messages.length()) { index ->
                val message = requireNotNull(messages.get(index) as? JSONObject)
                NotificationMessage(message.text("id"), message.optionalText("sender"), message.text("body"))
            }
        return NotificationContent(
            text("appLabel"),
            optionalText("conversation"),
            optionalText("title"),
            entries,
            requireNotNull(get("canReply") as? Boolean),
        )
    }

    private fun NotificationContent.json(): JSONObject =
        JSONObject()
            .put("appLabel", appLabel)
            .put("conversation", conversation ?: JSONObject.NULL)
            .put("title", title ?: JSONObject.NULL)
            .put("canReply", canReply)
            .put(
                "messages",
                JSONArray().apply {
                    messages.forEach { message ->
                        put(
                            JSONObject()
                                .put("id", message.id)
                                .put("sender", message.sender ?: JSONObject.NULL)
                                .put("body", message.body),
                        )
                    }
                },
            )

    private fun JSONObject.text(name: String): String = requireNotNull(get(name) as? String)

    private fun JSONObject.optionalText(name: String): String? {
        val value = get(name)
        require(value == JSONObject.NULL || value is String)
        return value as? String
    }
}
