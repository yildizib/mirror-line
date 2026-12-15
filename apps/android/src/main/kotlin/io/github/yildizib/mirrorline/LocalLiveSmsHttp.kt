package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import java.util.UUID

internal class LocalLiveSmsHttp(
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) {
    suspend fun exchange(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
    ): LiveSmsResponse {
        val request = action(link, envelope)
        return sendLocalRequest(link.liveSmsPath, LiveSmsResponse.Unavailable, request, open = open) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_OK -> {
                    response.read { LiveSmsResponse.Report(it.deliveryEnvelope()) }
                        ?: LiveSmsResponse.Unavailable
                }

                HttpURLConnection.HTTP_UNAVAILABLE -> {
                    if (response.getHeaderField("MirrorLine-Live-SMS") == "no-receiver") {
                        LiveSmsResponse.Offline
                    } else {
                        LiveSmsResponse.Unavailable
                    }
                }

                else -> {
                    LiveSmsResponse.Unavailable
                }
            }
        }
    }

    suspend fun receive(link: VerifiedDeliveryLink): LiveSmsRequest? {
        val request = ApiRequest("GET", link.credential)
        return sendLocalRequest("${link.liveSmsPath}/receive", null, request, open = open) { response ->
            if (response.responseCode == HttpURLConnection.HTTP_OK) {
                response.read {
                    val exchange = UUID.fromString(it.getString("exchange"))
                    LiveSmsRequest(exchange, it.getJSONObject("envelope").deliveryEnvelope())
                }
            } else {
                null
            }
        }
    }

    suspend fun report(
        link: VerifiedDeliveryLink,
        exchange: UUID,
        envelope: DeliveryEnvelope,
    ): Boolean =
        sendLocalRequest("${link.liveSmsPath}/result/$exchange", false, action(link, envelope), open = open) {
            it.responseCode == HttpURLConnection.HTTP_NO_CONTENT
        }
}

internal sealed interface LiveSmsResponse {
    data object Offline : LiveSmsResponse

    data object Unavailable : LiveSmsResponse

    data class Report(
        val envelope: DeliveryEnvelope,
    ) : LiveSmsResponse
}

internal data class LiveSmsRequest(
    val exchange: UUID,
    val envelope: DeliveryEnvelope,
)

private val VerifiedDeliveryLink.liveSmsPath: String
    get() = "/delivery/sms-live/${UUID.fromString(challengeId)}"

private fun action(
    link: VerifiedDeliveryLink,
    envelope: DeliveryEnvelope,
): ApiRequest = ApiRequest(token = link.credential, body = envelope.toDeliveryJson(), oneShot = true)

private inline fun <T> HttpURLConnection.read(parse: (JSONObject) -> T): T? =
    try {
        inputStream.bufferedReader().use { parse(JSONObject(it.readText())) }
    } catch (_: JSONException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    } catch (_: NoSuchElementException) {
        null
    }
